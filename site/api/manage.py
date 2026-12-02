"""
Commandes du backoffice, lancées par la CI dans le conteneur :

  python manage.py publish --platform android --version 1.0.0+42 --file /incoming/SenIci.apk
  python manage.py list

`publish` ajoute le fichier et en fait la version proposée sur le site
(sauf --no-current).
"""
import argparse
import sys
from contextlib import closing
from pathlib import Path

from app import PLATFORMS, add_release, connect


def main() -> int:
    parser = argparse.ArgumentParser(description="Backoffice SenIci")
    sub = parser.add_subparsers(dest="cmd", required=True)
    pub = sub.add_parser("publish", help="Ajoute un .apk ou un .exe")
    pub.add_argument("--platform", required=True, choices=sorted(PLATFORMS))
    pub.add_argument("--version", required=True)
    pub.add_argument("--file", required=True, type=Path)
    pub.add_argument("--no-current", action="store_true", help="Ne pas la proposer sur le site")
    sub.add_parser("list", help="Liste les versions")
    args = parser.parse_args()

    if args.cmd == "publish":
        if not args.file.is_file():
            print(f"Fichier introuvable : {args.file}", file=sys.stderr)
            return 1
        rid = add_release(args.platform, args.version, args.file, "CI", not args.no_current)
        print(f"Publié : {args.platform} {args.version} (id {rid})")
    else:
        with closing(connect()) as db:
            for r in db.execute("SELECT * FROM releases ORDER BY platform, id DESC"):
                mark = "*" if r["is_current"] else " "
                print(f"{mark} {r['platform']:8} {r['version']:20} {r['size']:>12} o  {r['downloads']:>6} téléch.  {r['source']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
