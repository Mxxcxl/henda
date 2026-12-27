"""python3 Tools/test_auto_update.py – prüft die Entscheidungen des Update-Dienstes ohne iPhone und ohne Xcode."""
import importlib.util
import os
import pathlib
import plistlib
import subprocess
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('auto_update', pathlib.Path(__file__).with_name('auto-update.py'))
U = importlib.util.module_from_spec(spec)
spec.loader.exec_module(U)
JETZT, TAG = 1_800_000_000, 86400


def fassung(stand, tage, version='1.0'):
    return {'stand': stand, 'ablauf': JETZT + tage * TAG, 'version': version, 'build': '1'}


class Bauen(unittest.TestCase):
    def grund(self, verbunden=False, kontakt=JETZT, **app):
        return U.muss_bauen(app, JETZT, verbunden, kontakt)

    def test_neuer_stand(self):
        self.assertEqual(self.grund(ziel='a'), 'neuer Stand')
        self.assertEqual(self.grund(ziel='b', bereit=fassung('a', 7)), 'neuer Stand')
        self.assertIsNone(self.grund(ziel='a', bereit=fassung('a', 7)))
        self.assertIsNone(self.grund())

    def test_signatur(self):
        self.assertEqual(self.grund(ziel='a', bereit=fassung('a', 2)), 'Signatur läuft ab')
        self.assertIsNone(self.grund(ziel='a', bereit=fassung('a', 2), kontakt=JETZT - 20 * TAG), 'iPhone lange nicht da')
        self.assertEqual(self.grund(ziel='a', bereit=fassung('a', -9), kontakt=0, verbunden=True), 'Signatur läuft ab')

    def test_fehlschlag_wird_nicht_dauernd_wiederholt(self):
        self.assertIsNone(self.grund(ziel='b', bereit=fassung('a', 7), fehler={'stand': 'b', 'zeit': JETZT - 60}))
        self.assertEqual(self.grund(ziel='b', bereit=fassung('a', 7), fehler={'stand': 'b', 'zeit': JETZT - 7 * 3600}), 'neuer Stand')
        self.assertEqual(self.grund(ziel='c', bereit=fassung('a', 7), fehler={'stand': 'b', 'zeit': JETZT - 60}), 'neuer Stand')


class Einspielen(unittest.TestCase):
    def test_nur_wenn_es_etwas_bringt(self):
        ja = lambda **app: U.muss_einspielen(app, JETZT)
        self.assertFalse(ja())
        self.assertTrue(ja(bereit=fassung('a', 7)))
        self.assertFalse(ja(bereit=fassung('a', 7), installiert=fassung('a', 7)))
        self.assertTrue(ja(bereit=fassung('b', 7), installiert=fassung('a', 7)))
        self.assertTrue(ja(bereit=fassung('a', 7), installiert=fassung('a', 1)), 'Signatur erneuern')
        self.assertFalse(ja(bereit=fassung('a', 1), installiert=fassung('a', 1)), 'gleiche Laufzeit')
        self.assertFalse(ja(bereit=fassung('b', -1), installiert=fassung('a', 1)), 'abgelaufene Fassung nie')

    def test_versionen(self):
        self.assertGreater(U.nummer('0.6.10', '1'), U.nummer('0.6.9', '99'))
        self.assertGreater(U.nummer('0.6.6', '13'), U.nummer('0.6.6', '12'))


class Quellen(unittest.TestCase):
    def test_ordner_erst_nach_ruhe(self):
        with tempfile.TemporaryDirectory() as t:
            ordner = pathlib.Path(t)
            for name in ('web/app.js', 'ios/Lenda.xcodeproj/x', 'ios/Info.plist', 'ios/App.swift'):
                (ordner / name).parent.mkdir(parents=True, exist_ok=True)
                (ordner / name).write_text('1')
                os.utime(ordner / name, (JETZT - 7200, JETZT - 7200))
            erst = U.ruhiger_stand(ordner, ['web', 'ios'], JETZT)
            self.assertTrue(erst)
            (ordner / 'ios/Info.plist').write_text('neu erzeugt')
            (ordner / 'ios/Lenda.xcodeproj/x').write_text('neu erzeugt')
            self.assertEqual(U.ruhiger_stand(ordner, ['web', 'ios'], JETZT), erst)
            (ordner / 'web/app.js').write_text('2')
            os.utime(ordner / 'web/app.js', (JETZT - 60, JETZT - 60))
            self.assertIsNone(U.ruhiger_stand(ordner, ['web', 'ios'], JETZT), 'daran wird noch gearbeitet')
            self.assertNotIn(U.ruhiger_stand(ordner, ['web', 'ios'], JETZT + 7200), (None, erst))

    def test_aeltere_fassung_ersetzt_keine_neuere(self):
        with tempfile.TemporaryDirectory() as t:
            datei = pathlib.Path(t) / 'web/app.js'
            datei.parent.mkdir()
            datei.write_text('1')
            os.utime(datei, (JETZT - 7200, JETZT - 7200))
            app = {'art': 'ordner', 'quelle': t, 'pfade': ['web'], 'bereit': {'stand': U.ruhiger_stand(pathlib.Path(t), ['web'], JETZT)}}
            self.assertFalse(U.ist_ueberholt(app, JETZT))
            datei.write_text('2')
            os.utime(datei, (JETZT - 60, JETZT - 60))
            self.assertTrue(U.ist_ueberholt(app, JETZT), 'wird gerade bearbeitet')
            self.assertTrue(U.ist_ueberholt(app, JETZT + 7200), 'fertig, aber noch nicht gebaut')
            self.assertFalse(U.ist_ueberholt({'art': 'git'}, JETZT))

    def test_nur_app_aenderungen_zaehlen(self):
        with tempfile.TemporaryDirectory() as t:
            def git(*a):
                return subprocess.run(['git', '-C', t, '-c', 'user.name=t', '-c', 'user.email=t@example.org', *a], check=True, capture_output=True, text=True).stdout.strip()
            git('init', '-q')
            for datei in ('App/a.swift', 'README.md'):
                (pathlib.Path(t) / datei).parent.mkdir(exist_ok=True)
                (pathlib.Path(t) / datei).write_text('1')
            git('add', '-A'), git('commit', '-qm', 'eins')
            alt = git('rev-parse', 'HEAD')
            (pathlib.Path(t) / 'README.md').write_text('2')
            git('commit', '-qam', 'zwei')
            self.assertFalse(U.geaendert(t, alt, ['App']))
            (pathlib.Path(t) / 'App/a.swift').write_text('2')
            git('commit', '-qam', 'drei')
            self.assertTrue(U.geaendert(t, alt, ['App']))



class Kabel(unittest.TestCase):
    def test_iphone_am_kabel(self):
        # Form der Antwort vom 27.12.2026 mit echtem iPhone, Seriennummer erfunden.
        antwort = [{'IORegistryEntryName': 'Tastatur', 'idVendor': 1}, {'IORegistryEntryName': 'iPhone', 'USB Serial Number': '00008140000000000000ABCD'}]
        echt, befehle = U.subprocess.run, []

        def ioreg(args, **mehr):
            befehle.append(args)
            return subprocess.CompletedProcess(args, 0, stdout=plistlib.dumps(antwort) if antwort else b'')
        U.subprocess.run = ioreg
        try:
            self.assertTrue(U.am_kabel('00008140-000000000000ABCD'))
            self.assertFalse(U.am_kabel('00008140-000000000000FFFF'), 'anderes Gerät')
            antwort = []
            self.assertFalse(U.am_kabel('00008140-000000000000ABCD'), 'nichts angesteckt')
        finally:
            U.subprocess.run = echt
        self.assertIn('IOUSBHostDevice', befehle[0], 'nur diese Abfrage enthält Seriennummern')


class NachgestelltesIPhone(unittest.TestCase):
    """Der ganze Ablauf beim Anstecken, nur devicectl und die Mitteilungen sind ersetzt."""

    def setUp(self):
        self.ordner = tempfile.TemporaryDirectory()
        self.gesperrt, self.sicherung_geht, self.schritte, self.meldungen = False, True, [], []
        self.drauf = {'version': '0.6.5', 'bundleVersion': '12'}
        self.alt = {n: getattr(U, n) for n in ('ORT', 'geraet', 'befehl', 'melde')}
        U.ORT, U.geraet, U.befehl, U.melde = pathlib.Path(self.ordner.name), self.geraet, self.befehl, self.meldungen.append
        self.app = {'name': 'Henda', 'bundle': 'de.beispiel', 'daten': ['Library/Application Support', 'Library/Preferences'],
                    'bereit': {**fassung('neu', 7, '0.6.6'), 'build': '13', 'pfad': '/x.app'}}

    def tearDown(self):
        for name, wert in self.alt.items():
            setattr(U, name, wert)
        self.ordner.cleanup()

    def geraet(self, args, timeout=40):
        if 'lockState' in args:
            return {'passcodeRequired': self.gesperrt, 'unlockedSinceBoot': True}
        if 'install' in args:
            self.schritte.append('installiert')
            self.drauf = {'version': '0.6.6', 'bundleVersion': '13'}
            return {}
        return {'apps': [self.drauf] if self.drauf else []}

    def befehl(self, args, timeout=60, **mehr):
        if not self.sicherung_geht:
            raise RuntimeError('kein Zugriff')
        self.schritte.append('gesichert')
        pathlib.Path(args[-1]).mkdir()

    def einspielen(self, stand=None):
        return U.einspielen('henda', self.app, {'udid': 'X'}, {} if stand is None else stand, JETZT)

    def test_erst_sichern_dann_einspielen(self):
        self.assertEqual(self.einspielen(), 'aktuell')
        self.assertEqual(self.schritte, ['gesichert', 'gesichert', 'installiert'])
        self.assertEqual(self.app['installiert']['version'], '0.6.6')
        self.assertFalse(U.muss_einspielen(self.app, JETZT), 'danach ist nichts mehr zu tun')
        self.assertIn('Henda 0.6.6 ist auf dem iPhone', self.meldungen[0])

    def test_gesperrt_meldet_sich_einmal(self):
        self.gesperrt, stand = True, {}
        self.assertEqual([self.einspielen(stand), self.einspielen(stand)], ['wartet auf Entsperren'] * 2)
        self.assertEqual((self.schritte, len(self.meldungen)), ([], 1))
        self.gesperrt = False
        self.assertEqual(self.einspielen(stand), 'aktuell')

    def test_ohne_sicherung_kein_ersetzen(self):
        self.sicherung_geht = False
        self.assertIn('nichts ersetzt', self.einspielen())
        self.assertEqual(self.schritte, [])
        self.assertEqual(list((U.ORT / 'sicherungen/henda').iterdir()), [])

    def test_geloeschte_und_neuere_app_bleiben_unberuehrt(self):
        self.drauf = None
        self.assertIn('nicht ungefragt', self.einspielen())
        self.drauf = {'version': '0.7.0', 'bundleVersion': '14'}
        self.assertIn('neuere Fassung', self.einspielen())
        self.assertEqual(self.schritte, [])

    def test_nur_fuenf_sicherungen(self):
        for i in range(8):
            (U.ORT / 'sicherungen/henda' / f'2020010{i}-000000').mkdir(parents=True)
        self.einspielen()
        rest = sorted(x.name for x in (U.ORT / 'sicherungen/henda').iterdir())
        self.assertEqual(len(rest), 5)
        self.assertFalse(rest[-1].startswith('2020'), 'die neue bleibt')


if __name__ == '__main__':
    unittest.main()
