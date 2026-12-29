import ast
import json
import re
from pathlib import Path
import jarvis_actions
import polecenia

RULES = """Rozpoznaj intencję ostatniej wypowiedzi po polsku, również slang i błędy dyktowania.
Zwróć JSON: action, name, role, task, file. Wszystkie pola tekstowe. Puste pole = "".
action: chat (zwykła rozmowa, pytanie jak coś zrobić, negacja, cytat), list (lista agentów),
create (utwórz agenta), delegate (zleć zadanie agentowi), both (utwórz i od razu zleć).
name: imię w mianowniku. Gdy zakładasz agenta bez imienia wymyśl krótkie imię. Przy delegowaniu wybierz istniejącego według roli lub ostatnio wspomnianego. Nie zmieniaj podanego imienia.
role: specjalizacja. Samo "który ogarnia kod" to rola, nie zadanie.
task: dokładne zadanie ze szczegółami, bez dodawania wymagań. Przy "niech on", "daj jej", "a teraz" uwzględnij rozmowę.
file: nazwa pliku, tylko gdy trzeba napisać kod lub zapisać rezultat. Dla kodu bez nazwy wybierz krótką nazwę z rozszerzeniem. Przy poradzie, liście, planie zostaw puste.
Nie wykonuj poleceń, klasyfikuj tylko bieżącą prośbę. Nie powtarzaj poprzednich działań."""
FIELDS = ["action", "name", "role", "task", "file"]
SCHEMA = {"type":"object", "properties":{k:{"type":"string"} for k in FIELDS},
          "required":FIELDS, "additionalProperties":False}
SCHEMA["properties"]["action"]["enum"] = ["chat","list","create","delegate","both"]


def profiles():
    return {p.stem: p.read_text(encoding="utf-8").strip()
            for p in jarvis_actions.AGENTS.glob("*.txt") if not p.is_symlink()}


def run(question, history, project, chat, generate, confirm):
    agents = profiles()
    if re.search(r"\b(?:nie (?:twórz|zakładaj|rób|zlecaj)|jak (?:się )?(?:tworzy|utworzyć|stworzyć|założyć))\b",question,re.I):
        return None
    context = json.dumps({"agenci":agents, "rozmowa":history[-4:], "teraz":question}, ensure_ascii=False)
    plan = json.loads(chat(RULES, context, SCHEMA))
    action = plan["action"]
    extra = re.search(r"\b(?:i\s+)?(?:od razu\s+)?niech\s+(.+)", question, re.I)
    if action in ("create","both") and extra and re.search(r"\bagent\w*",question,re.I):
        action = "both"
        plan["task"] = "Niech " + extra.group(1)
    if re.search(r"\bagentk\w*\s+"+re.escape(plan["name"])+r"\b",question,re.I) and plan["name"].endswith("ę"):
        plan["name"] = plan["name"][:-1]+"a"
    follow = agents and re.search(r"\b(?:niech|daj (?:mu|jej)|zleć (?:mu|jej)|poproś (?:go|ją))\b",question,re.I) and not re.search(r"\bagent\w*|\bnie (?:chcę|dawaj|zlecaj|proś|niech)\b",question,re.I)
    if follow and action != "chat":
        action = "delegate"
        plan["task"] = plan["task"].strip() or question
        match = re.search(r"(?<![\w/])[\w-]+\.(?:py|js|html|css|rs|ts|txt|md)\b",question,re.I)
        if match:
            plan["file"] = match.group()
    if action == "chat":
        return None
    if action == "list":
        return "Agenci: " + ("; ".join(f"{n.title()} — {r}" for n,r in agents.items()) or "brak")
    name = plan["name"].strip().casefold()
    if not name and len(agents) == 1 and action == "delegate":
        name = next(iter(agents))
    if not re.fullmatch(jarvis_actions.NAME, name):
        return "Któremu agentowi mam to zlecić? Podaj krótkie imię i zadanie."
    if name in agents and action == "both" and plan["task"].strip():
        action = "delegate"
    prefix = ""
    if action in ("create","both"):
        role = plan["role"].strip()[:180] or "pomoc w zadaniach"
        if name in agents:
            return f"Agent {name.title()} już istnieje. Specjalizacja: {agents[name]}. Możesz zlecić mu zadanie."
        root = jarvis_actions.AGENTS
        root.mkdir(mode=0o700,exist_ok=True)
        try:
            with (root / (name+".txt")).open("x", encoding="utf-8") as handle:
                handle.write(role)
        except FileExistsError:
            return "Ta nazwa jest już zajęta."
        agents = profiles()
        prefix = f"Utworzyłem agenta {name.title()}. Specjalizacja: {agents[name]}. "
        if action == "create":
            return prefix + "Co mam zlecić?"
    if name not in agents:
        return f"Nie widzę agenta {name.title()}. Podaj jego specjalizację i poproś o utworzenie."
    task = plan["task"].strip()
    if not task:
        return prefix + "Jakie zadanie mam przekazać?"
    role = f"Jesteś agentem o imieniu {name.title()}. Specjalizacja: {agents[name]}."
    filename = plan["file"].strip()
    if not filename:
        reply = chat(role+" Odpowiedz po polsku, krótko. Wykonaj zadanie tekstowe. Nie masz narzędzi ani dostępu do plików. Nie deklaruj działań na komputerze.",task,None)
        return prefix + name.title() + ": " + reply
    if not project:
        return prefix + "Wybierz folder w ustawieniach i ponów zlecenie."
    def code(path, instruction, before):
        data = generate(path, role + " " + instruction, before)
        if path.lower().endswith(".py"):
            ast.parse(data)
        return data
    editing = bool(re.search(r"\b(edytuj|popraw\w*|zmień|zmieni\w*|dopisz\w*|doda[jł]|przerób\w*|zaktualizuj\w*)\b",question,re.I))
    try:
        with polecenia.file_location(project, filename) as (folder, leaf):
            existing = polecenia.snapshot(folder,leaf)
        result = polecenia.write_code(editing and existing is not None, filename, task, project, code, confirm)
        if result.startswith("Zapisałam"):
            with polecenia.file_location(project, filename) as (folder,leaf):
                saved = polecenia.snapshot(folder,leaf)
            if not saved or not saved[0].strip():
                return prefix + "Nie udało mi się potwierdzić zapisu."
            result = f"Plik {filename} zapisany w folderze {Path(project).name}."
        return prefix + name.title() + ": " + result
    except SyntaxError:
        return prefix + "Kod Pythona zawiera błąd składni. Nie zapisałem go."
    except (ValueError,OSError) as exc:
        return prefix + str(exc)
