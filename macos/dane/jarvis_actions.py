import os
import re
import subprocess
from pathlib import Path
import polecenia

AGENTS = Path(__file__).resolve().parent / "agenci-jarvisa"
NAME = r"([a-zA-ZĄąĆćĘęŁłŃńÓóŚśŹźŻż][\w-]{0,39})"
START = r"(?:otwórz|uruchom|włącz|ustaw głośność)\b"


EDITOR = r"(?:(?:visual studio|v\s*s)\s*(?:code|cod|kod|kode|cd))"
CREATE_HTML = r"(?:utworz|stworz|zaloz|zrob) (?:mi )?(?:(?:prosty|nowy|podstawowy) )?projekt (?:w )?html"
OPEN_FOLDER = r"(?:otworz|uruchom) (?:(?:go|projekt|folder|caly folder) )?(?:w )?" + EDITOR
JOIN = r" (?:i(?: potem)?|a potem|a nastepnie|nastepnie) "


def html_project(project):
    if not project:
        return "Wybierz folder projektu w ustawieniach Wektora i powtórz polecenie."
    editor = next((root / "Visual Studio Code.app" for root in polecenia.APP_FOLDERS
                   if (root / "Visual Studio Code.app").is_dir()), None)
    if not editor:
        return "Nie znalazłem zainstalowanego Visual Studio Code."
    template = Path(__file__).parent / "szablony/html"
    files = {f: (template / f).read_bytes() for f in ("index.html", "style.css")}
    with polecenia.file_location(project, "index.html") as (root, _):
        for number in range(1, 10001):
            name = "projekt-html" if number == 1 else f"projekt-html-{number}"
            try:
                os.mkdir(name, 0o755, dir_fd=root)
                break
            except FileExistsError:
                continue
        else:
            return "Nie znalazłem wolnej nazwy folderu."
        folder = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=root)
        created = []
        try:
            for filename, data in files.items():
                fd = os.open(filename, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644, dir_fd=folder)
                created.append(filename)
                with os.fdopen(fd, "wb") as stream:
                    stream.write(data)
        except OSError:
            for filename in created:
                os.unlink(filename, dir_fd=folder)
            os.rmdir(name, dir_fd=root)
            raise
        finally:
            os.close(folder)
    path = Path(project) / name
    try:
        subprocess.run([editor / "Contents/Resources/app/bin/code", "--new-window", path],
                       check=True, timeout=30, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return f"Utworzyłem projekt w {path}, ale nie udało się otworzyć folderu w Visual Studio Code."
    return f"Utworzyłem projekt {name} i otworzyłem jego folder w Visual Studio Code."


def route(text, project, generate, confirm):
    text = re.sub(r"^(?:(?:hej|halo)[, ]+)?(?:wektor(?:ze)?|jarvis(?:ie)?|dżarwis(?:ie)?)[, :.!]+", "", text.strip(), flags=re.I).rstrip(".!?")
    words = " ".join(re.sub(r"[^a-z0-9 ]", " ", polecenia.normalized(text)).split())
    if (re.fullmatch(CREATE_HTML + JOIN + OPEN_FOLDER, words)
            or re.fullmatch(OPEN_FOLDER + JOIN + CREATE_HTML, words)):
        return html_project(project)
    create = re.fullmatch(r"(?:utwórz|stwórz) (?:lokalnego )?agenta (?:o nazwie )?" + NAME + r"(?: do (.{1,180}))?", text, re.I)
    if create:
        AGENTS.mkdir(mode=0o700, exist_ok=True)
        try:
            with (AGENTS / (create[1].casefold()+".txt")).open("x", encoding="utf-8") as f:
                f.write(create[2] or "pisania kodu")
        except FileExistsError:
            return f"Agent {create[1]} już istnieje."
        return f"Agent {create[1]} jest gotowy. Kawa opcjonalna."
    if text.casefold() in ("pokaż agentów", "wymień agentów", "lista agentów"):
        return "Lokalni agenci: " + (", ".join(sorted(p.stem for p in AGENTS.glob("*.txt"))) or "jeszcze żadnego") + "."
    job = re.fullmatch(r"(?:agent|agencie) " + NAME + r"[, :]+(.+)", text, re.I|re.S)
    if job:
        profile = AGENTS / (job[1].casefold()+".txt")
        if not profile.is_file():
            return "Najpierw utwórz agenta o tej nazwie."
        task = polecenia.parse_file(job[2])
        if not task:
            return "Podaj zadanie, na przykład: utwórz plik suma.py z opisem dodaj dwie liczby."
        role = profile.read_text().strip()
        def agent_code(name, instruction, before):
            return generate(name, f"Twoja specjalizacja: {role}. Zadanie: {instruction}", before)
        return polecenia.write_code(*task, project, agent_code, confirm)
    if re.match(START, text, re.I):
        steps = re.split(r"\s*[,]?\s+(?:i(?: potem)?|a potem|następnie)\s+(?="+START+r")", text, flags=re.I)
        if len(steps)>1:
            results = []
            for step in steps:
                try:
                    result = polecenia.route(step.strip(" ,."), project, generate, confirm)
                except (ValueError, OSError, subprocess.SubprocessError) as error:
                    result = str(error)
                results.append(result or "Nie rozpoznaję kroku.")
                if not result or not result.startswith(("Otworzyłam", "Głośność ustawiona")):
                    break
            return " ".join(results).replace("Otworzyłam", "Otworzyłem")
    result = polecenia.route(text, project, generate, confirm)
    return result.replace("Otworzyłam","Otworzyłem").replace("Zapisałam","Zapisałem") if result else None
