# CLAUDE.md - days-and-keys

> Dieses Repo folgt einem festen Software-Entwicklungsstandard. Verbindliche Kurzregeln:
>
> - **Jede Änderung über die CI-Pipeline (GitHub Actions)** - nie manuell/ad-hoc deployen.
> - **Issues & Bugs → GitHub-Issues** in DIESEM Repo.
> - **Roadmap → `ROADMAP.md` + GitHub-Milestones** - keine Insel-Roadmap im Fließtext.
> - **Jeder Commit referenziert ein Issue** (`… (#42)` bzw. `fixes #42`).
> - Secrets nie in Git.

## Was dieses Repo ist

App, mit der eine Person ihren Status jederzeit festhält, mit selbst bearbeitbaren Formularen, automatischen Datenquellen,
feldgenauen Freigaben und Mustererkennung. Stack (`docs/architektur.md`): Rust-Kern `dak-core`
mit libsodium, UniFFI, Android mit Kotlin und Jetpack Compose, iOS mit Swift und SwiftUI, keine
WebView (AE-04). M1 hält den Status lokal fest,
ohne Server; Etebase ist verworfen (#2). Protokoll: `docs/protokoll.md` (Teil A, M1) und
`docs/protokoll-freigaben.md` (Teil B, M1.5).
Noch kein Deploy-Ziel. Konzept und Leitplanken: `README.md`.

## Invarianten (bei jeder Änderung prüfen)

1. **Der Server sieht keinen Klartext**, auch keine Feldnamen, Formulardefinitionen oder Orte.
   Wer etwas serverseitig auswerten will, hat das Konzept verlassen.
2. **Kein Generalschlüssel**, keine Hintertür für Eltern, Admins oder Betreiber.
3. **Der Client wird nicht vom Datenserver nachgeladen.** Keine Änderung, die Code zur Laufzeit
   vom Server holt.
4. **Krypto nur aus geprüften Bausteinen** (libsodium), Protokolländerungen erst in
   `docs/protokoll.md` bzw. `docs/protokoll-freigaben.md` (#3), dann im Code. Widerspricht ein
   anderes Dokument dem Protokoll, gilt `docs/protokoll.md`.
5. **Keine echten Personen- oder Gesundheitsdaten in Repo, Tests oder Issues.** Testdaten sind
   erfunden.

## Pipeline

`.github/workflows/ci.yml` läuft bei jedem PR und auf `main`: `governance` (Pflichtdateien,
Issue-Bezug in Titel und Commits, keine langen Gedankenstriche), `sicherheit` (Gitleaks über die
Historie, `cargo-deny`, `cargo-audit`), `kern` (fmt, clippy, Tests, Lastprobe), `android`
(unter anderem keine INTERNET-Berechtigung, nur freigegebene exportierte Komponenten nach
`android/pruefung/`), `ios`. Zusätzlich prüft das Lab-Jenkins jeden `main`-Stand und jeden PR
aus diesem Repo mit den Scans der internen Pipeline-Bibliothek (Gitleaks, Semgrep, Bandit,
Dependency-Check, Trivy, SBOM) und meldet den Commit-Status `blackfort/sicherheit` (#109).
`main` ist geschützt: Merge nur per PR mit allen sechs grünen Pflicht-Checks, keine
Force-Pushes. Actions sind auf Commits gepinnt. Ausnahmen von Scanner-Regeln nur gezielt an der
Fundstelle (`nosemgrep: <regel>`, `# nosec <id>`) mit Begründung, nie global.

**Abhängigkeits-Updates (#180, M-14):** Renovate läuft im Lab-Jenkins (Job `renovate-github`,
Konfiguration `christian/renovate-config`, Regeln in `renovate.json`). Updates frühestens 14 Tage
nach Erscheinen, Sicherheitsmeldungen (OSV) sofort. Zusammengeführt wird automatisch per GitHub
Auto-Merge, also nur mit allen sechs grünen Pflicht-Checks. Ausgenommen sind Majors und die
Bibliotheken aus `AUDITS.md` samt Rust-Toolchain: dort öffnet Renovate nur den PR (Label `human`),
die Prüfung nach `docs/protokoll.md` Abschnitt 16 bleibt von Hand. Commits und PR-Titel tragen
`(#180)`. `main` wird täglich neu geprüft, auch ohne Commit: `.github/workflows/taeglich.yml`
(cargo-deny, cargo-audit) und der Jenkins-Job `days-and-keys-sicherheit`, der bei rotem `main`
ein Issue mit Label `security` öffnet und es wieder schließt, sobald `main` grün ist.

## Bauen

`cd core && cargo test --locked` (Toolchain aus `core/rust-toolchain.toml`). Der Kern hat keine
Netzabhängigkeit; libsodium wird aus dem signierten, gebündelten Quellarchiv gebaut.
