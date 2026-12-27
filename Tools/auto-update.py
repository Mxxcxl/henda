#!/usr/bin/env python3
"""Hält die eigenen iPhone-Apps aktuell, sobald das iPhone am Mac steckt.

  python3 Tools/auto-update.py einrichten [--lenda ORDNER] [--henda-bundle ID] [--udid UDID] [--team TEAM]
  python3 Tools/auto-update.py status
  python3 Tools/auto-update.py abschalten

Der Dienst baut neue Stände vorab (Henda: `main` auf GitHub, Ordner-Apps: sobald 20 Minuten Ruhe ist),
sichert beim Anstecken die App-Daten, spielt die App ein und erneuert die Signatur, bevor sie nach
7 Tagen abläuft (kostenlose Apple-ID). Das iPhone muss dafür per Kabel verbunden und entsperrt sein.
Geräte- und Team-Kennung stehen nur in der lokalen Einstellungsdatei, nie im Repo.
"""
import argparse
import datetime as dt
import fcntl
import hashlib
import json
import os
import pathlib
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile

LABEL = 'de.henda.auto-update'
HAUS = pathlib.Path.home()
ORT = HAUS / 'Library/Application Support/Henda/AutoUpdate'
WERK = HAUS / 'Library/Caches/henda-auto-update'  # ohne Leerzeichen, darf jederzeit gelöscht werden
AGENT = HAUS / 'Library/LaunchAgents' / f'{LABEL}.plist'
PROFILE = HAUS / 'Library/Developer/Xcode/UserData/Provisioning Profiles'
TAG = 86400
NACHSEHEN = 30 * 60        # so oft nach neuen Ständen sehen, dazu bei jedem Anstecken
RUHE = 20 * 60             # Ordner-Apps erst bauen, wenn so lange niemand daran gearbeitet hat
PAUSE = 6 * 3600           # nach einem Fehlschlag denselben Stand erst dann wieder versuchen
ERNEUERN = 3 * TAG         # Signatur erneuern, wenn sie kürzer gilt
PLATZ = 4 * 1024 ** 3      # so viel freier Speicher muss zum Bauen da sein
SICHERUNGEN = 5

HENDA = {
    'name': 'Henda', 'art': 'git', 'quelle': 'https://github.com/Mxxcxl/henda.git', 'projekt': '.', 'schema': 'VitalCockpit',
    'team_variable': 'HENDA_TEAM_ID', 'basis': 'de.vitalcockpit.app', 'pruefen': 'Tools/verify-health-signing.sh',
    'pfade': ['App', 'Core', 'Shared', 'VitalWidget', 'project.yml', 'web/photos', 'web/js/koerper3d.js', 'web/js/koerper3d-daten.js'],
    'daten': ['Library/Application Support', 'Library/Preferences'],
}
LENDA = {
    'name': 'Lenda', 'art': 'ordner', 'projekt': 'ios', 'schema': 'Lenda', 'team_variable': 'LENDA_TEAM', 'basis': 'de.lenda.app',
    'bundle': 'de.lenda.app', 'vorher': ['node', 'tools/sw_bauen.mjs'], 'pfade': ['web', 'ios', 'tools/sw_bauen.mjs'],
    'daten': ['Library/Application Support/Lenda'],
}
NICHT_KOPIEREN = ['.git', '.wrangler', 'node_modules', '.DS_Store', '*.xcodeproj', 'sicherungen', 'build']


# ---------- Entscheidungen (ohne Nebenwirkung, siehe Tools/test_auto_update.py) ----------

def muss_bauen(app, jetzt, verbunden, kontakt):
    """Grund für einen neuen Bau oder None. `ziel` ist der neueste Stand, `bereit` der zuletzt gebaute."""
    ziel, bereit = app.get('ziel'), app.get('bereit')
    if not ziel:
        return None
    fehler = app.get('fehler') or {}
    if fehler.get('stand') == ziel and jetzt - fehler.get('zeit', 0) < PAUSE:
        return None
    if not bereit or bereit['stand'] != ziel:
        return 'neuer Stand'
    if bereit['ablauf'] - jetzt < ERNEUERN and (verbunden or jetzt - kontakt < 14 * TAG):
        return 'Signatur läuft ab'
    return None


def muss_einspielen(app, jetzt):
    bereit, drauf = app.get('bereit'), app.get('installiert')
    if not bereit or bereit['ablauf'] - jetzt < 3600:
        return False
    if not drauf or drauf['stand'] != bereit['stand']:
        return True
    return drauf['ablauf'] - jetzt < ERNEUERN and bereit['ablauf'] - drauf['ablauf'] > TAG / 2


def nummer(version, build):
    return tuple(int(x) for x in re.findall(r'\d+', str(version))), int(re.sub(r'\D', '', str(build)) or 0)


# ---------- Werkzeuge ----------

def lade(pfad, sonst):
    try:
        return json.loads(pfad.read_text())
    except (OSError, ValueError):
        return sonst


def schreibe(pfad, wert):
    neu = pfad.with_suffix('.neu')
    neu.write_text(json.dumps(wert, ensure_ascii=False, indent=2) + '\n')
    neu.chmod(0o600)
    neu.replace(pfad)


def befehl(args, timeout=60, **mehr):
    r = subprocess.run([str(a) for a in args], capture_output=True, text=True, timeout=timeout, **mehr)
    if r.returncode:
        raise RuntimeError((r.stderr.strip() or r.stdout.strip() or str(args[0]))[-600:])
    return r.stdout


def geraet(args, timeout=40):
    with tempfile.TemporaryDirectory() as ordner:
        ziel = pathlib.Path(ordner) / 'antwort.json'
        befehl(['/usr/bin/xcrun', 'devicectl', '--timeout', timeout - 5, '--json-output', ziel, *args], timeout)
        return json.loads(ziel.read_text())['result']


def am_kabel(udid):
    """Steckt das iPhone per USB? Fragt nur den Mac, das iPhone merkt davon nichts."""
    def enthalten(wert):
        if isinstance(wert, dict):
            return any(enthalten(v) for v in wert.values())
        if isinstance(wert, list):
            return any(enthalten(v) for v in wert)
        return isinstance(wert, str) and wert.replace('-', '').lower() == udid.replace('-', '').lower()
    # Mit `-p IOUSB` allein nennt ioreg nur Namen. Die Seriennummern stehen erst in der Abfrage nach Geräteklasse.
    roh = subprocess.run(['/usr/sbin/ioreg', '-r', '-c', 'IOUSBHostDevice', '-a', '-d', '1'], capture_output=True, timeout=15).stdout
    return bool(roh) and enthalten(plistlib.loads(roh))


def melde(text):
    print(dt.datetime.now().strftime('%d.%m. %H:%M'), text, flush=True)
    skript = 'on run a\ndisplay notification (item 1 of a) with title "iPhone-Apps"\nend run'
    subprocess.run(['/usr/bin/osascript', '-e', skript, text], capture_output=True, timeout=20)


def profil(app_pfad):
    roh = subprocess.run(['/usr/bin/security', 'cms', '-D', '-i', str(app_pfad)], capture_output=True, timeout=20).stdout
    return plistlib.loads(roh)


def zeit(datum):
    return datum.replace(tzinfo=dt.timezone.utc).timestamp()


# ---------- Neueste Stände ----------

def ruhiger_stand(ordner, pfade, jetzt):
    """Fingerabdruck eines Ordners oder None, solange dort noch gearbeitet wird."""
    dateien = []
    for pfad in pfade:
        start = ordner / pfad
        for datei in [start] if start.is_file() else sorted(start.rglob('*')):
            teile = datei.relative_to(ordner).parts
            if datei.is_file() and not any(pathlib.PurePath(t).match(m) for t in teile for m in NICHT_KOPIEREN):
                dateien.append(datei)
    # Info.plist und die Offline-Liste entstehen beim Bauen neu und zählen nicht als Änderung.
    dateien = [d for d in dateien if d.name not in ('Info.plist', 'sw.js')]
    if not dateien or jetzt - max(d.stat().st_mtime for d in dateien) < RUHE:
        return None
    summe = hashlib.sha256()
    for datei in dateien:
        summe.update(str(datei.relative_to(ordner)).encode() + b'\0' + hashlib.sha256(datei.read_bytes()).digest())
    return summe.hexdigest()[:40]


def ist_ueberholt(app, jetzt):
    """Ordner-Apps werden beim Entwickeln auch von Hand aufgespielt. Eine ältere fertige Fassung darf die nicht ersetzen."""
    return app['art'] == 'ordner' and ruhiger_stand(pathlib.Path(app['quelle']), app['pfade'], jetzt) != app['bereit']['stand']


def neuester_stand(schluessel, app, jetzt):
    if app['art'] == 'ordner':
        ordner = pathlib.Path(app['quelle'])
        return ruhiger_stand(ordner, app['pfade'], jetzt) if ordner.is_dir() else None
    kopf = befehl(['/usr/bin/git', 'ls-remote', app['quelle'], 'refs/heads/main'], 40).split()
    if not kopf:
        return None
    neu, bereit = kopf[0], app.get('bereit')
    if not bereit:
        return neu
    if app.get('gesehen') == neu:
        return app.get('ziel')
    # Betrifft die Änderung die iPhone-App überhaupt? Reine Web- und Doku-Änderungen lösen keinen Bau aus.
    gleich = bereit['stand'] == neu or not geaendert(hole_git(schluessel, app), bereit['stand'], app['pfade'])
    app['gesehen'] = neu
    return bereit['stand'] if gleich else neu


def geaendert(quelle, alt, pfade):
    return subprocess.run(['/usr/bin/git', '-C', str(quelle), 'diff', '--quiet', alt, 'HEAD', '--', *pfade], capture_output=True).returncode != 0


def hole_git(schluessel, app):
    quelle = WERK / schluessel / 'quelle'
    if not (quelle / '.git').is_dir():
        shutil.rmtree(quelle, ignore_errors=True)
        quelle.parent.mkdir(parents=True, exist_ok=True)
        befehl(['/usr/bin/git', 'clone', '--quiet', '--depth', '1', '--branch', 'main', app['quelle'], quelle], 600)
    else:
        befehl(['/usr/bin/git', '-C', quelle, 'fetch', '--quiet', '--depth', '1', 'origin', 'main'], 300)
        befehl(['/usr/bin/git', '-C', quelle, 'reset', '--quiet', '--hard', 'FETCH_HEAD'])
        befehl(['/usr/bin/git', '-C', quelle, 'clean', '-fdxq'])
    return quelle


# ---------- Bauen ----------

def lege_alte_profile_weg(app, jetzt):
    """Xcode benutzt ein Profil bis zum letzten Tag weiter. Nur die fast abgelaufenen dieser App kommen beiseite."""
    weg = WERK / 'profile'
    weg.mkdir(parents=True, exist_ok=True)
    bewegt = []
    for datei in PROFILE.glob('*.mobileprovision'):
        try:
            p = profil(datei)
            kennung = p['Entitlements']['application-identifier'].split('.', 1)[1]
            if kennung in (app['bundle'], app['bundle'] + '.widget') and zeit(p['ExpirationDate']) - jetzt < ERNEUERN:
                shutil.move(str(datei), str(weg / datei.name))
                bewegt.append((weg / datei.name, datei))
        except (KeyError, IndexError, ValueError, OSError, subprocess.TimeoutExpired):
            continue
    return bewegt


def baue(schluessel, app, cfg, jetzt):
    ziel = app['ziel']
    arbeit = WERK / schluessel
    if app['art'] == 'git':
        quelle = hole_git(schluessel, app)
        ziel = befehl(['/usr/bin/git', '-C', quelle, 'rev-parse', 'HEAD']).strip()
    else:
        quelle = arbeit / 'quelle'
        quelle.mkdir(parents=True, exist_ok=True)
        ausser = [x for m in NICHT_KOPIEREN for x in ('--exclude', m)]
        befehl(['/usr/bin/rsync', '-a', '--delete', *ausser, app['quelle'].rstrip('/') + '/', f'{quelle}/'], 300)
    umgebung = {**os.environ, app['team_variable']: cfg['team'], 'PATH': f"{HAUS}/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"}
    if app.get('vorher'):
        befehl(app['vorher'], 120, cwd=quelle, env=umgebung)
    projekt = quelle / app['projekt']
    befehl(['xcodegen', 'generate', '--quiet'], 120, cwd=projekt, env=umgebung)
    datei = projekt / f"{app['schema']}.xcodeproj/project.pbxproj"
    text = datei.read_text()
    for ende in ('', '.widget'):
        text = text.replace(f"PRODUCT_BUNDLE_IDENTIFIER = {app['basis']}{ende};", f"PRODUCT_BUNDLE_IDENTIFIER = {app['bundle']}{ende};")
    datei.write_text(text)

    bau, protokoll = arbeit / 'bau', ORT / f'bau-{schluessel}.log'
    bewegt = lege_alte_profile_weg(app, jetzt)
    try:
        with protokoll.open('w') as log:
            fertig = subprocess.run(
                ['/usr/bin/nice', '-n', '10', '/usr/bin/xcodebuild', 'build', '-project', str(projekt / f"{app['schema']}.xcodeproj"), '-scheme', app['schema'],
                 '-configuration', 'Release', '-destination', 'generic/platform=iOS', '-derivedDataPath', str(bau), '-allowProvisioningUpdates',
                 '-allowProvisioningDeviceRegistration', f"DEVELOPMENT_TEAM={cfg['team']}", 'COMPILER_INDEX_STORE_ENABLE=NO'],
                stdout=log, stderr=subprocess.STDOUT, env=umgebung, timeout=45 * 60).returncode
        if fertig:
            fehler = [z.strip() for z in protokoll.read_text(errors='replace').splitlines() if 'error:' in z]
            raise RuntimeError(fehler[0][:300] if fehler else 'Bau fehlgeschlagen')
        ergebnis = bau / 'Build/Products/Release-iphoneos' / f"{app['schema']}.app"
        bereit = pruefe(app, cfg, ergebnis, quelle)
    except BaseException:
        for hier, dort in bewegt:
            if hier.exists() and not dort.exists():
                shutil.move(str(hier), str(dort))
        raise
    fach = ORT / 'fertig' / schluessel
    neu = fach.with_name(schluessel + '.neu')
    shutil.rmtree(neu, ignore_errors=True)
    neu.mkdir(parents=True)
    befehl(['/usr/bin/ditto', ergebnis, neu / ergebnis.name], 300)
    shutil.rmtree(fach, ignore_errors=True)
    neu.replace(fach)
    shutil.rmtree(bau, ignore_errors=True)
    return {**bereit, 'stand': ziel, 'pfad': str(fach / ergebnis.name), 'gebaut': jetzt}


def pruefe(app, cfg, pfad, quelle):
    befehl(['/usr/bin/codesign', '--verify', '--deep', '--strict', pfad], 120)
    if app.get('pruefen'):
        befehl(['/bin/bash', quelle / app['pruefen'], pfad], 60)
    info = plistlib.loads((pfad / 'Info.plist').read_bytes())
    if info['CFBundleIdentifier'] != app['bundle']:
        raise RuntimeError('Die gebaute App hat eine andere Kennung als die auf dem iPhone.')
    p = profil(pfad / 'embedded.mobileprovision')
    if cfg['udid'] not in p.get('ProvisionedDevices', []):
        raise RuntimeError('Die Signatur gilt nicht für dieses iPhone.')
    return {'version': info['CFBundleShortVersionString'], 'build': str(info['CFBundleVersion']), 'ablauf': zeit(p['ExpirationDate'])}


# ---------- Einspielen ----------

def einspielen(schluessel, app, cfg, stand, jetzt):
    """Gibt den neuen Zustand in Worten zurück. Ohne gelungene Sicherung wird nichts ersetzt."""
    udid, bereit = cfg['udid'], app['bereit']
    try:
        sperre = geraet(['device', 'info', 'lockState', '--device', udid])
        if sperre.get('passcodeRequired') or not sperre.get('unlockedSinceBoot', False):
            raise RuntimeError('gesperrt')
        apps = geraet(['device', 'info', 'apps', '--device', udid, '--bundle-id', app['bundle']])['apps']
    except (RuntimeError, subprocess.TimeoutExpired):
        if not stand.get('entsperren_gemeldet'):
            stand['entsperren_gemeldet'] = True
            melde(f"iPhone bitte entsperren, dann kommt {app['name']} {bereit['version']} darauf.")
        return 'wartet auf Entsperren'
    if not apps:
        app['warten_bis'] = jetzt + 3600
        return 'App ist nicht auf dem iPhone, wird nicht ungefragt installiert'
    if nummer(apps[0].get('version', 0), apps[0].get('bundleVersion', 0)) > nummer(bereit['version'], bereit['build']):
        app['warten_bis'] = jetzt + 3600
        return 'auf dem iPhone ist schon eine neuere Fassung'

    sicherung = ORT / 'sicherungen' / schluessel / dt.datetime.now().strftime('%Y%m%d-%H%M%S')
    sicherung.mkdir(parents=True, mode=0o700)
    try:
        for quelle in app['daten']:
            befehl(['/usr/bin/xcrun', 'devicectl', '--timeout', '170', 'device', 'copy', 'from', '--device', udid, '--domain-type', 'appDataContainer',
                    '--domain-identifier', app['bundle'], '--source', quelle, '--destination', sicherung / quelle.replace('/', '_')], 180)
    except (RuntimeError, subprocess.TimeoutExpired) as fehler:
        shutil.rmtree(sicherung, ignore_errors=True)
        app['warten_bis'] = jetzt + 300
        if not app.get('sicherung_gemeldet'):
            app['sicherung_gemeldet'] = True
            melde(f"{app['name']} wurde nicht aktualisiert: Die Daten auf dem iPhone ließen sich nicht sichern.")
        return f'Sicherung ging nicht, nichts ersetzt: {str(fehler)[-160:]}'
    for alt in sorted(sicherung.parent.iterdir())[:-SICHERUNGEN]:
        shutil.rmtree(alt, ignore_errors=True)
    app['warten_bis'] = jetzt + 120  # scheitert die Installation, nicht sofort wieder sichern
    geraet(['device', 'install', 'app', '--device', udid, bereit['pfad']], 240)
    danach = geraet(['device', 'info', 'apps', '--device', udid, '--bundle-id', app['bundle']])['apps']
    if not danach or nummer(danach[0]['version'], danach[0]['bundleVersion']) != nummer(bereit['version'], bereit['build']):
        app['warten_bis'] = jetzt + 600
        return 'Installation nicht bestätigt'
    app['installiert'] = {k: bereit[k] for k in ('stand', 'version', 'build', 'ablauf')}
    app['installiert']['zeit'] = jetzt
    melde(f"{app['name']} {bereit['version']} ist auf dem iPhone, gültig bis {dt.datetime.fromtimestamp(bereit['ablauf']):%d.%m. %H:%M}.")
    return 'aktuell'


# ---------- Ablauf ----------

def lauf():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))  # beim Abmelden sauber aufräumen, statt mitten im Bau zu enden
    cfg = lade(ORT / 'einstellungen.json', None)
    if not cfg:
        return
    with (ORT / 'auto-update.lock').open('a') as schloss:
        try:
            fcntl.flock(schloss, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        stand = lade(ORT / 'stand.json', {'apps': {}})
        vorher = json.dumps(stand, sort_keys=True)
        try:
            schritt(cfg, stand)
        finally:
            if json.dumps(stand, sort_keys=True) != vorher:
                schreibe(ORT / 'stand.json', stand)


def schritt(cfg, stand):
    jetzt = dt.datetime.now().timestamp()
    verbunden = am_kabel(cfg['udid'])
    neu_dran = verbunden and not stand.get('verbunden')
    stand['verbunden'] = verbunden
    if neu_dran:
        stand['kontakt'] = jetzt
        stand['entsperren_gemeldet'] = False
    nachsehen = neu_dran or jetzt - stand.get('nachgesehen', 0) > NACHSEHEN
    if nachsehen:
        stand['nachgesehen'] = jetzt
    for schluessel, fest in cfg['apps'].items():
        app = stand['apps'].setdefault(schluessel, {})
        app.update(fest)
        if neu_dran:
            app.pop('warten_bis', None)
            app.pop('sicherung_gemeldet', None)
        try:
            if nachsehen:
                app['ziel'] = neuester_stand(schluessel, app, jetzt) or app.get('ziel')
            grund = muss_bauen(app, jetzt, verbunden, stand.get('kontakt', 0))
            if grund and darf_bauen(app, stand, jetzt):
                app['zustand'] = f'wird gebaut ({grund})'
                schreibe(ORT / 'stand.json', stand)
                try:
                    app['bereit'] = baue(schluessel, app, cfg, jetzt)
                    app['ziel'] = app['bereit']['stand']
                    app['fehler'] = None
                    app['zustand'] = 'bereit, wartet auf das iPhone'
                except (RuntimeError, OSError, KeyError, ValueError, subprocess.TimeoutExpired) as fehler:
                    if (app.get('fehler') or {}).get('stand') != app['ziel']:
                        melde(f"{app['name']}: Der neue Stand ließ sich nicht bauen. Auf dem iPhone bleibt die bisherige Fassung.")
                    app['fehler'] = {'stand': app['ziel'], 'zeit': jetzt, 'text': str(fehler)[-300:]}
                    app['zustand'] = 'Bau fehlgeschlagen'
            if muss_einspielen(app, jetzt) and jetzt >= app.get('warten_bis', 0) and am_kabel(cfg['udid']):
                if ist_ueberholt(app, dt.datetime.now().timestamp()):
                    app['zustand'] = 'wartet, am Ordner wird gerade gearbeitet'
                else:
                    app['zustand'] = einspielen(schluessel, app, cfg, stand, jetzt)
        except (RuntimeError, OSError, KeyError, ValueError, subprocess.TimeoutExpired) as fehler:
            app['zustand'] = f'neuer Versuch folgt: {str(fehler)[-200:]}'


def darf_bauen(app, stand, jetzt):
    if subprocess.run(['/usr/bin/pgrep', '-x', 'xcodebuild'], capture_output=True).returncode == 0:
        app['zustand'] = 'wartet, bis ein anderer Bau fertig ist'
        return False
    if shutil.disk_usage(HAUS).free < PLATZ:
        app['zustand'] = 'wartet auf freien Speicherplatz (mindestens 4 GB)'
        if jetzt - stand.get('platz_gemeldet', 0) > TAG:
            stand['platz_gemeldet'] = jetzt
            melde(f"{app['name']} kann gerade nicht gebaut werden: Der Mac hat weniger als 4 GB frei.")
        return False
    return True


# ---------- Befehle ----------

def einrichten(a):
    alt = lade(ORT / 'einstellungen.json', {})
    udid = a.udid or alt.get('udid')
    if not udid:
        iphones = [g['hardwareProperties']['udid'] for g in geraet(['list', 'devices'])['devices']
                   if g.get('hardwareProperties', {}).get('platform') == 'iOS' and g['hardwareProperties'].get('reality') == 'physical']
        if len(iphones) != 1:
            sys.exit(f'{len(iphones)} iPhones gefunden. Bitte mit --udid festlegen.')
        udid = iphones[0]
    teamdatei = HAUS / 'Developer/henda/.henda-team'
    team = a.team or alt.get('team') or (teamdatei.read_text().strip() if teamdatei.exists() else '')
    if not re.fullmatch(r'[A-Z0-9]{10}', team):
        sys.exit('Team-ID fehlt. Bitte mit --team angeben (Xcode → Einstellungen → Accounts).')
    apps = alt.get('apps', {})
    bundle = a.henda_bundle or apps.get('henda', {}).get('bundle')
    if not bundle:
        gefunden = geraet(['device', 'info', 'apps', '--device', udid, '--filter', 'bundleIdentifier BEGINSWITH "de.vitalcockpit.app"'])['apps']
        if len(gefunden) != 1:
            sys.exit('Henda auf dem iPhone nicht eindeutig gefunden. Bitte --henda-bundle angeben.')
        bundle = gefunden[0]['bundleIdentifier']
    apps['henda'] = {**HENDA, 'bundle': bundle}
    if a.lenda:
        apps['lenda'] = {**LENDA, 'quelle': str(pathlib.Path(a.lenda).expanduser().resolve())}
    elif 'lenda' in apps:
        apps['lenda'] = {**LENDA, 'quelle': apps['lenda']['quelle']}
    ORT.mkdir(parents=True, exist_ok=True, mode=0o700)
    schreibe(ORT / 'einstellungen.json', {'udid': udid, 'team': team, 'apps': apps})
    skript = ORT / 'auto-update.py'
    if pathlib.Path(__file__).resolve() != skript:
        shutil.copyfile(__file__, skript)
    AGENT.write_bytes(plistlib.dumps({
        'Label': LABEL, 'ProgramArguments': ['/usr/bin/python3', str(skript), 'lauf'], 'RunAtLoad': True, 'StartInterval': 20,
        # Nicht „Background“: Damit liefe der Bau nur auf den Sparkernen und dauerte dreimal so lange. Rücksicht nimmt `nice`.
        'ProcessType': 'Standard', 'StandardOutPath': str(ORT / 'dienst.log'), 'StandardErrorPath': str(ORT / 'dienst.log'),
    }))
    bereich = f'gui/{os.getuid()}'
    subprocess.run(['/bin/launchctl', 'bootout', f'{bereich}/{LABEL}'], capture_output=True)
    stand = lade(ORT / 'stand.json', {'apps': {}})
    stand.pop('nachgesehen', None)  # gleich nachsehen, nicht erst in 30 Minuten
    schreibe(ORT / 'stand.json', stand)
    befehl(['/bin/launchctl', 'bootstrap', bereich, AGENT])
    print('Eingerichtet für:', ', '.join(x['name'] for x in apps.values()))


def abschalten():
    subprocess.run(['/bin/launchctl', 'bootout', f'gui/{os.getuid()}/{LABEL}'], capture_output=True)
    AGENT.unlink(missing_ok=True)
    print(f'Dienst abgeschaltet. Sicherungen liegen weiter in {ORT}.')


def status():
    stand = lade(ORT / 'stand.json', {'apps': {}})
    datum = lambda t: f'{dt.datetime.fromtimestamp(t):%d.%m.%Y %H:%M}'
    print('Dienst:', 'läuft' if AGENT.exists() else 'nicht eingerichtet', '· iPhone am Kabel:', 'ja' if stand.get('verbunden') else 'nein')
    for app in stand['apps'].values():
        print(f"{app['name']}: {app.get('zustand', 'noch nichts passiert')}")
        for titel, feld in (('gebaut', 'bereit'), ('auf dem iPhone', 'installiert')):
            if app.get(feld):
                w = app[feld]
                print(f"  {titel}: {w['version']} ({w['build']}), Stand {w['stand'][:7]}, gültig bis {datum(w['ablauf'])}")
        if app.get('fehler'):
            print(f"  Fehler: {app['fehler']['text']}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('befehl', choices=['einrichten', 'status', 'abschalten', 'lauf'])
    for name in ('--udid', '--team', '--henda-bundle', '--lenda'):
        p.add_argument(name)
    a = p.parse_args()
    {'einrichten': lambda: einrichten(a), 'status': status, 'abschalten': abschalten, 'lauf': lauf}[a.befehl]()


if __name__ == '__main__':
    main()
