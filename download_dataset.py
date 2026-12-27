"""
download_dataset.py - Download the PlantVillage dataset automatically.

Usage:
    python download_dataset.py                 # downloads, prints the folder path
Or from train.py:
    python train.py --download

Method 1 (default): kagglehub  - usually works with NO login for this public dataset.
Method 2 (fallback): Kaggle CLI - needs kaggle.json (Kaggle > Settings > API > Create New Token).
                     Put it in ~/.kaggle/kaggle.json, or in the current folder.
"""
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

SLUG = "abdallahalidev/plantvillage-dataset"


def _via_kagglehub():
    import kagglehub  # pip install kagglehub
    return Path(kagglehub.dataset_download(SLUG))


def _via_kaggle_cli(dest="PlantVillage_raw"):
    kj = Path("kaggle.json")
    home = Path.home() / ".kaggle"
    if kj.exists() and not (home / "kaggle.json").exists():
        home.mkdir(exist_ok=True)
        shutil.copy(kj, home / "kaggle.json")
        os.chmod(home / "kaggle.json", 0o600)
    if not (home / "kaggle.json").exists() and not os.environ.get("KAGGLE_KEY"):
        raise RuntimeError("kaggle.json not found. Upload it or set KAGGLE_USERNAME / KAGGLE_KEY.")
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "kaggle"], check=True)
    Path(dest).mkdir(exist_ok=True)
    subprocess.run(["kaggle", "datasets", "download", "-d", SLUG, "-p", dest], check=True)
    for z in Path(dest).glob("*.zip"):
        with zipfile.ZipFile(z) as f:
            f.extractall(dest)
        z.unlink()
    return Path(dest)


def get_dataset():
    """Return the path of the downloaded PlantVillage folder."""
    try:
        print("Downloading PlantVillage with kagglehub ...")
        p = _via_kagglehub()
    except Exception as e:
        print(f"kagglehub failed ({e}).\nTrying Kaggle CLI ...")
        p = _via_kaggle_cli()
    print("Dataset ready at:", p)
    return str(p)


if __name__ == "__main__":
    get_dataset()
