// SPDX-License-Identifier: MPL-2.0
//
// Nur für Screenshots/Entwicklung. Kompiliert ausschließlich in Debug-Builds
// (release.yml baut mit -configuration Release, also NIE im App-Store-Build).
// Aktiv nur mit dem Startargument -demoSeed; ohne das Argument passiert nichts.
#if DEBUG
import Foundation

extension AppZustand {
    /// true, wenn die App mit -demoSeed gestartet wurde.
    static var demoAktiv: Bool { CommandLine.arguments.contains("-demoSeed") }

    /// Richtet bei Bedarf einen Demo-Tresor mit erfundenen, rückdatierten Einträgen ein
    /// und öffnet ihn. Mit -screen <name> wird direkt der gewünschte Tab gezeigt.
    func demoVorbereiten() {
        switch (try? kern.lage()) ?? .nichtEingerichtet {
        case .nichtEingerichtet:
            do { try demoEinrichten(); demoBefuellen() } catch { hinweis = meldung(error) }
        case .gesperrt(let generation, _, _, _):
            if let (a, b) = try? Schluesselbund.lesen(generation: generation) { try? kern.entsperren(kk: a, kkH: b) }
        default: break
        }
        nachEntsperren(navigieren: false)
        demoSeiteSetzen()
    }

    private func demoSeiteSetzen() {
        guard let i = CommandLine.arguments.firstIndex(of: "-screen"), i + 1 < CommandLine.arguments.count else { seite = .start; return }
        switch CommandLine.arguments[i + 1] {
        case "verlauf": seite = .verlauf
        case "eintraege": seite = .eintraege
        case "medikamente": seite = .medikamente
        case "mehr", "einstellungen": seite = .einstellungen
        case "hilfe": seite = .hilfe
        default: seite = .start
        }
    }

    private func demoEinrichten() throws {
        // Den Schlüsselbund bewusst NICHT nutzen: er verlangt einen Geräte-Code und
        // Benutzeranwesenheit (Face ID / Code), die ein CI-Simulator nicht hat. Nach
        // einrichtungAbschliessen ist der Kern ohnehin offen (eigene Sitzung), und da jeder
        // Demo-Start frisch einrichtet, wird nie neu entsperrt - der Schlüsselbund ist unnötig.
        let e = try kern.einrichtungBeginnen(tageswechselMin: 240)
        let probe = e.probe.map { e.woerter[Int($0)] }
        try kern.einrichtungAbschliessen(probe: probe, kkUmhuellung: nil, kkHUmhuellung: nil)
    }

    private func zeit(_ tageZurueck: Double, stunde: Int) -> Zeitpunkt {
        let zone = TimeZone.current
        let d = Date().addingTimeInterval(-tageZurueck * 86400 + Double(stunde - 12) * 3600)
        return Zeitpunkt(utcMs: Int64(d.timeIntervalSince1970 * 1000),
                         versatzMin: Int32(zone.secondsFromGMT(for: d) / 60), zone: zone.identifier)
    }

    /// Erfindet eine Antwort passend zum Feldtyp; nur Zahlenfelder, Text/Auswahl bleiben leer.
    private func demoAntwort(_ q: FrageAnsicht, _ t: Double) -> AntwortEingabe? {
        let lo = q.min ?? 0, hi = q.max ?? 10
        // sanfte Aufwärtsbewegung über die Zeit plus etwas Schwankung
        let anteil = max(0.0, min(1.0, 1.0 - t / 90.0))
        let welle = sin(t / 6.0) * 0.18
        func wert(_ niedrigGut: Bool) -> Int64 {
            let p = niedrigGut ? (1.0 - anteil) : anteil
            let v = Double(lo) + (Double(hi) - Double(lo)) * min(1.0, max(0.0, p * 0.7 + 0.2 + welle))
            return Int64((v).rounded())
        }
        switch q.feldart {
        case .skala, .stufen:
            let niedrigGut = (q.frage.contains("Unruhe") || q.frage.contains("Anspannung") || q.frage.contains("Müdigkeit") || q.frage.contains("gereizt"))
            return AntwortEingabe(messdefId: q.messdefId, zustand: .beantwortet, zahl: wert(niedrigGut), text: nil, auswahl: [], aktivGesetzt: true)
        case .jaNein:
            return AntwortEingabe(messdefId: q.messdefId, zustand: .beantwortet, zahl: anteil > 0.5 ? 1 : 0, text: nil, auswahl: [], aktivGesetzt: true)
        case .dauer, .zahl:
            return AntwortEingabe(messdefId: q.messdefId, zustand: .beantwortet, zahl: min(max(Int64(30 + Int(t) % 90), lo), hi), text: nil, auswahl: [], aktivGesetzt: true)
        default:
            return nil
        }
    }

    /// Legt für ein Status-Formular rückdatierte Einträge an. Beantwortet nur sichtbare, unbedingte
    /// Fragen: eine zugeklappte Gruppe ("Seit dem letzten Status") oder eine bedingte Frage (nur bei
    /// passender Einnahme sichtbar) würde den ganzen Status ungültig machen, weil der Kern jede
    /// Antwort auf eine nicht gezeigte Frage ablehnt und dann den kompletten Eintrag verwirft.
    private func demoStatusSeed(_ schluessel: String, stunden: [Int], bisTage: Double) {
        guard let f = try? kern.formular(schluessel: schluessel) else { return }
        let bedingt: Set<String> = ["wirkung_jetzt", "seit_viele_angefangen"]
        let fragen = f.gruppen.filter { !$0.zugeklappt }.flatMap { $0.fragen }.filter { !bedingt.contains($0.schluessel) }
        var t = 0.0
        while t < bisTage {
            for stunde in stunden {
                let antworten = fragen.compactMap { demoAntwort($0, t) }
                if !antworten.isEmpty {
                    _ = try? kern.statusSpeichern(e: StatusEingabe(formularId: f.id, zeitpunkt: zeit(t, stunde: stunde),
                        antworten: antworten, blockOffen: false, ausEntwurf: nil, korrekturVon: nil))
                }
            }
            t += 1.5
        }
    }

    private func demoBefuellen() {
        // Stimmung morgens und abends (status_jetzt) plus ein Tagesabschluss am Abend, der die
        // Faktoren (Bewegung, Tageslicht ...) für den Verlaufsvergleich liefert.
        demoStatusSeed("status_jetzt", stunden: [8, 20], bisTage: 90)
        demoStatusSeed("tagesabschluss", stunden: [21], bisTage: 90)
        // ein Beispiel-Präparat (erfundener, neutraler Name) und ein paar Einnahmen
        let praep = try? kern.praeparatSpeichern(p: PraeparatDaten(id: "", handelsname: "Beispielmittel",
            wirkstoff: nil, staerke: "10 mg", form: "Tablette",
            plan: [Planzeit(uhrzeitMin: 8 * 60, dosis: "1", wochentage: 0b1111111)],
            bedarf: false, wirkungSpuerbar: true, aktiv: true, erinnerung: false, statusNachMin: nil))
        if let einnahme = try? kern.formular(schluessel: "einnahme"), let p = praep {
            for tag in stride(from: 0.0, to: 20.0, by: 1.0) {
                _ = try? kern.ereignisErfassen(e: EreignisEingabe(formularId: einnahme.id, zeitpunkt: zeit(tag, stunde: 8),
                    antworten: [], praeparatId: p, korrekturVon: nil))
            }
        }
        for (schluessel, tag, stunde) in [("mahlzeit", 1.0, 12), ("bewegung", 2.0, 17), ("alkohol", 3.0, 19), ("mahlzeit", 4.0, 19)] {
            if let fe = try? kern.formular(schluessel: schluessel) {
                _ = try? kern.ereignisErfassen(e: EreignisEingabe(formularId: fe.id, zeitpunkt: zeit(tag, stunde: stunde),
                    antworten: [], praeparatId: nil, korrekturVon: nil))
            }
        }
        try? kern.krisenplanSetzen(text: "Wenn es mir sehr schlecht geht:\n- kurz nach draußen, ein paar Minuten gehen\n- eine vertraute Person anrufen\n- bei akuter Gefahr die 112")
    }
}
#endif
