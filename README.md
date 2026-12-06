# Löschbezirk Verwaltung

Webanwendung für einen Löschbezirk der Freiwilligen Feuerwehr:

- **Mitglieder** mit Dienstgrad, Funktionen, Abteilung, Eintritt und Lehrgängen
- **Übungen & Anwesenheit** mit **Statistik** (Quote je Mitglied ab Eintritt, Stunden, Monate, Übungsarten, CSV-Export)
- **Jahresplan**: Termine pflegen oder als Liste einfügen, Plan als PDF/Bild ablegen, Anwesenheit direkt zum Termin erfassen
- **Einsätze** mit Stichwort, Kategorie, Zeiten, Fahrzeugen, Kräften und Bericht
- **Dokumente** (z. B. FwDV) hochladen, durchsuchen und im Browser lesen

Die Seite ist reines HTML/JavaScript ohne Build-Schritt. Daten, Login und Dateien liegen in **Supabase**.

## Einrichtung

### 1. Supabase
1. Projekt anlegen (Region z. B. Frankfurt, `eu-central-1`).
2. Im **SQL Editor** den Inhalt von `supabase/migrations/20261206000000_init.sql` ausführen.
   Das legt Tabellen, Zugriffsregeln (Row Level Security) und den privaten Dateispeicher `dateien` an.
3. Unter **Authentication → URL Configuration** die spätere Adresse der Website als *Site URL* eintragen.
4. URL und `anon`-Key aus **Project Settings → API** in `config.js` eintragen.
   Der anon-Key ist öffentlich gedacht; geschützt wird alles über Login und RLS.

### 2. Website online stellen
Den Ordner so wie er ist veröffentlichen, z. B.:
- **Netlify** oder **Vercel**: Repository verbinden, kein Build-Befehl, Ausgabeordner `/`.
- **GitHub Pages**: Settings → Pages → Branch `main`, Ordner `/` (bei privaten Repos nur mit GitHub Pro).

### 3. Erste Anmeldung
- Das **erste Konto**, das sich registriert, wird automatisch **Admin**.
- Alle weiteren Konten warten auf Freigabe. Der Admin vergibt unter **Einstellungen → Benutzer & Rechte** die Rolle
  *Führungskraft* (alles eintragen und hochladen) oder *Mitglied* (nur ansehen).

## Rollen
| Rolle | Darf |
|---|---|
| Admin | alles, dazu Einstellungen und Benutzer verwalten |
| Führungskraft | Mitglieder, Übungen, Termine, Einsätze, Dokumente anlegen, ändern, löschen |
| Mitglied | alles ansehen und Dokumente lesen |
| Wartet auf Freigabe | nichts |

## Lokal ansehen
Beliebigen statischen Server im Ordner starten, z. B. `python3 -m http.server 8080`, dann http://localhost:8080 öffnen.
