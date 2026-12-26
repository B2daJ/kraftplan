"""Schreibt die Quelle (AltSource) für BariStore: python3 quelle.py besitzer/repo version ipa"""
import datetime, hashlib, json, pathlib, sys

repo, version, ipa = sys.argv[1:4]
daten = pathlib.Path(ipa).read_bytes()
basis = f"https://github.com/{repo}/releases"
print(json.dumps({
    "name": "Kraftplan",
    "identifier": "com.asbemj.kraftplan.quelle",
    "sourceURL": f"{basis}/latest/download/quelle.json",
    "apps": [{
        "name": "Kraftplan",
        "bundleIdentifier": "com.asbemj.kraftplan",
        "developerName": repo.split("/")[0],
        "subtitle": "Krafttraining mit Claude",
        "localizedDescription": "Trainingsplan, animierte Übungen, Pausenuhr und Rückmeldung von Claude.",
        "iconURL": f"{basis}/latest/download/icon.png",
        "tintColor": "FF6B4A",
        "category": "lifestyle",
        "versions": [{
            "version": version,
            "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "localizedDescription": f"Version {version}",
            "downloadURL": f"{basis}/download/v{version}/Kraftplan.ipa",
            "size": len(daten),
            "sha256": hashlib.sha256(daten).hexdigest(),
            "minOSVersion": "18.0",
        }],
        "appPermissions": {"entitlements": [], "privacy": {"NSHealthShareUsageDescription": "Zeigt den Puls während des Trainings."}},
    }],
    "news": [],
}, ensure_ascii=False, indent=2))
