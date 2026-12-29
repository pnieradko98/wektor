"""Jawne polecenia Emmy. Tekst modelu jest zapisywany wyłącznie jako treść pliku."""
import difflib
import os
import re
import secrets
import stat
import subprocess
import unicodedata
from contextlib import contextmanager, ExitStack
from pathlib import Path

EXTENSIONS = {".py", ".js", ".jsx", ".ts", ".tsx", ".html", ".css", ".swift", ".go", ".rs",
              ".java", ".c", ".h", ".cpp", ".hpp", ".cs", ".kt", ".rb", ".json", ".md", ".txt"}
APP_FOLDERS = [Path("/System/Applications"), Path("/System/Applications/Utilities"),
               Path("/Applications"), Path("/Applications/Utilities"), Path.home() / "Applications"]
ALIASES = {"kalkulator": "calculator", "notatki": "notes", "kalendarz": "calendar",
           "podglad": "preview", "edytor tekstu": "textedit", "muzyka": "music",
           "ustawienia systemowe": "system settings"}
UNITS = "zero jeden dwa trzy cztery pięć sześć siedem osiem dziewięć".split()
TEENS = "dziesięć jedenaście dwanaście trzynaście czternaście piętnaście szesnaście siedemnaście osiemnaście dziewiętnaście".split()
TENS = "dwadzieścia trzydzieści czterdzieści pięćdziesiąt sześćdziesiąt siedemdziesiąt osiemdziesiąt dziewięćdziesiąt".split()
NUMBERS = {name: n for n, name in enumerate(UNITS + TEENS)}
for tens, name in enumerate(TENS, 2):
    NUMBERS[name] = tens * 10
    for unit in range(1, 10):
        NUMBERS[name + " " + UNITS[unit]] = tens * 10 + unit
NUMBERS["sto"] = 100


def normalized(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.casefold().replace("ł", "l"))
                   if not unicodedata.combining(c))


def launch(name):
    key = normalized(name.strip(" .,!?„”\""))
    wanted = ALIASES.get(key, key)
    matches = [p for root in APP_FOLDERS if root.is_dir() for p in root.glob("*.app")
               if normalized(p.stem) == wanted]
    if not matches:
        return f"Nie znalazłam aplikacji o nazwie {name}."
    subprocess.run(["/usr/bin/open", "-a", str(matches[0])], check=True)
    return f"Otworzyłam aplikację {name}."


def set_volume(number):
    number = number.strip().lower()
    value = int(number) if re.fullmatch(r"[0-9]{1,3}", number) else NUMBERS.get(number)
    if value is None or not 0 <= value <= 100:
        return "Podaj głośność od zera do stu procent."
    # Only a validated integer enters this fixed AppleScript instruction.
    subprocess.run(["/usr/bin/osascript", "-e", f"set volume output volume {value}"], check=True)
    return f"Głośność ustawiona na {value} procent."


def parse_file(command):
    match = re.match(r"^(utwórz|stwórz|edytuj|zmodyfikuj|zmień)\s+(?:nowy\s+)?plik\s+(.+)$", command, re.I | re.S)
    if not match:
        return None
    editing = match[1].casefold() in {"edytuj", "zmodyfikuj", "zmień"}
    parts = re.split(r"\s*[:;]\s*|\s*,?\s+(?:z opisem|i (?:w nim )?(?:napisz|dodaj)|który|aby|tak aby|tak żeby)\s+",
                     match[2], maxsplit=1, flags=re.I)
    if len(parts) != 2 or not parts[1].strip():
        raise ValueError("Podaj nazwę pliku oraz opis po słowach „z opisem”.")
    name = parts[0].strip(" ,„”\"`")
    python_name = re.match(r"^pyt(?:h)?ona?\s+(?:o nazwie\s+)?(.+)$", name, re.I)
    if python_name:
        name = python_name[1].strip(' „”"')
        if not Path(name).suffix:
            name += ".py"
    name = re.sub(r"\s+kropka\s+", ".", name, flags=re.I)
    name = re.sub(r"\s+ukośnik\s+", "/", name, flags=re.I)
    return editing, name, parts[1].strip()


@contextmanager
def file_location(project, name):
    pieces = name.split("/")
    if not pieces or any(not re.fullmatch(r"[\w-][\w .-]*", p) or p.endswith((" ", "."))
                         or len(p) > 160 for p in pieces) or Path(name).suffix.lower() not in EXTENSIONS:
        raise ValueError("Podaj względną nazwę pliku źródłowego w wybranym projekcie, na przykład powitanie.py.")
    if not project or not Path(project).is_absolute() or ".." in Path(project).parts:
        raise ValueError("Wybierz folder projektu w ustawieniach Emmy.")
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    with ExitStack() as stack:
        try:
            fd = os.open("/", flags)
            stack.callback(os.close, fd)
            for part in (*Path(project).parts[1:], *pieces[:-1]):
                fd = os.open(part, flags, dir_fd=fd)
                stack.callback(os.close, fd)
        except OSError as error:
            raise ValueError("Folder projektu lub podfolder jest niedostępny. Wybierz istniejący folder bez dowiązań.") from error
        yield fd, pieces[-1]


def snapshot(folder, name):
    try:
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    except FileNotFoundError:
        return None
    except OSError as error:
        raise ValueError("Nie mogę bezpiecznie otworzyć tego pliku.") from error
    with os.fdopen(fd, "rb") as source:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > 16000:
            raise ValueError("Wybierz pojedynczy plik tekstowy do 16 KB bez dowiązań.")
        data = source.read(16001)
        if len(data) > 16000:
            raise ValueError("Plik przekracza 16 KB.")
        try:
            content = data.decode("utf-8")
        except UnicodeDecodeError as error:
            raise ValueError("Wybierz plik tekstowy w kodowaniu UTF-8.") from error
        return (content, info.st_ino, stat.S_IMODE(info.st_mode), info.st_mtime_ns)


def write_code(editing, name, instruction, project, generate, confirm):
    with file_location(project, name) as (folder, leaf):
        original = snapshot(folder, leaf)
        if editing and original is None:
            return f"Plik {name} jeszcze nie istnieje. Możesz użyć polecenia utwórz plik."
        if not editing and original is not None:
            return f"Plik {name} już istnieje. Aby go zmienić, użyj polecenia edytuj plik."
        before = original[0] if original else ""
        code = generate(name, instruction, before)
        if original and code == before:
            return f"Plik {name} ma już tę treść."
        if original:
            diff = "".join(difflib.unified_diff(before.splitlines(True), code.splitlines(True),
                                                fromfile=name, tofile=name))
            if not confirm(name, diff):
                return "Anulowano edycję."
        tmp = ".emma-" + secrets.token_hex(12)
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=folder)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as out:
                out.write(code)
                if original:
                    os.fchmod(out.fileno(), original[2] & 0o777)
            with file_location(project, name) as (current, _):
                if not os.path.samestat(os.fstat(current), os.fstat(folder)) or snapshot(folder, leaf) != original:
                    return "Plik lub jego folder zmienił się w czasie przygotowywania kodu. Powtórz polecenie."
                if original:
                    os.replace(tmp, leaf, src_dir_fd=folder, dst_dir_fd=folder)
                else:
                    os.link(tmp, leaf, src_dir_fd=folder, dst_dir_fd=folder, follow_symlinks=False)
        finally:
            try:
                os.unlink(tmp, dir_fd=folder)
            except FileNotFoundError:
                pass
        return f"Zapisałam plik {name}."


def route(text, project, generate, confirm):
    command = re.sub(r"^(?:(?:hej[, ]+)?emm[ao]|proszę)[, !:]+", "", text.strip(), flags=re.I).strip().rstrip(".!?")
    app = re.fullmatch(r"(?:otwórz|uruchom|włącz)\s+(?:aplikację|program)\s+(.+)", command, re.I)
    if app:
        return launch(app[1])
    shortcut = re.fullmatch(r"(?:otwórz|uruchom|włącz)\s+(.+)", command, re.I)
    if shortcut:
        if re.search(r"\s+(?:i|a potem|następnie)\s+", shortcut[1], re.I):
            return "Podaj jedno polecenie naraz. Na przykład: otwórz aplikację Visual Studio Code."
        return launch(shortcut[1])
    volume = re.fullmatch(r"ustaw\s+głośność\s+(?:na\s+)?(.+?)(?:\s*%|\s+procent(?:y|ów)?)?", command, re.I)
    if volume:
        return set_volume(volume[1])
    file = parse_file(command)
    if file:
        return write_code(*file, project, generate, confirm)
    return None
