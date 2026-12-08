"""Build deterministic Windows installer and mod-only archives from explicit inputs."""
import argparse
import hashlib
import io
from pathlib import Path
from urllib.request import urlopen
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
URL = "https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v3.0.1/UE4SS_v3.0.1.zip"
SHA256 = "4b47d4bceddd2f561a4e395bfa00924ccfc945af576a2d0c613e6537846c57ec"
MOD = "YawAutoPilotHUD"


def write_archive(name, files):
    out = ROOT / "dist" / name
    out.parent.mkdir(exist_ok=True)
    with ZipFile(out, "w") as package:
        for path, data in sorted(files.items()):
            entry = ZipInfo(path)
            entry.compress_type = ZIP_DEFLATED
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            package.writestr(entry, data)
    print(hashlib.sha256(out.read_bytes()).hexdigest(), out.name)


def build(loader):
    if hashlib.sha256(loader).hexdigest() != SHA256:
        raise ValueError("UE4SS archive checksum mismatch")
    mod = {f"{MOD}/{name}": (ROOT / MOD / name).read_bytes()
           for name in ("Scripts/main.lua", "enabled.txt")}
    files = {"payload/Mods/" + path: data for path, data in mod.items()}
    with ZipFile(io.BytesIO(loader)) as upstream:
        for name in ("UE4SS.dll", "dwmapi.dll"):
            files["payload/" + name] = upstream.read(name)
        settings = upstream.read("UE4SS-settings.ini").decode().splitlines()
    override = {"MajorVersion": "4", "MinorVersion": "27", "GuiConsoleEnabled": "0"}
    for i, line in enumerate(settings):
        key = line.partition("=")[0].strip()
        if key in override:
            settings[i] = f"{key} = {override.pop(key)}"
    if override:
        raise ValueError("Unexpected settings in official release")
    files["payload/UE4SS-settings.ini"] = ("\r\n".join(settings) + "\r\n").encode()
    files["payload/Mods/mods.txt"] = b"; Mods with enabled.txt are loaded automatically.\r\n"
    for name in ("Install.cmd", "Uninstall.cmd", "Manage.ps1", "UE4SS-LICENSE.txt"):
        data = (ROOT / "packaging" / name).read_bytes()
        if name.endswith(".cmd"):
            data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
        files[name] = data
    files["README.md"] = (ROOT / "README.md").read_bytes()
    write_archive(f"{MOD}-Windows.zip", {f"{MOD}-Setup/{p}": d for p, d in files.items()})
    write_archive(f"{MOD}-ModOnly.zip", mod)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--loader-zip", type=Path)
    args = parser.parse_args()
    if args.loader_zip:
        archive = args.loader_zip.read_bytes()
    else:
        with urlopen(URL, timeout=60) as response:
            archive = response.read()
    build(archive)
