# MNCHROME CREATE

Modpack pro Minecraft 1.21.1 (NeoForge): Create + Aeronautics, zoo, stavění, poklady z těžby a bossové.

- `pack/` – pack ve formátu packwiz, z něj se instance aktualizuje při spuštění hry
- `tools/mods.txt` – seznam modů, jeden Modrinth slug na řádek
- `goals/`, `spawner-treasure/`, `tweaks/` – vlastní datové mody
- `treasure/create-loot.json` – Create kořist v pokladech Mine Treasure podle biomů
- `tools/datapacks.json` – datapacky pro všechny světy (načítá je Moonlight)
- `config/` – přibalené nastavení

## Instalace

1. Stáhněte `.mrpack` z [poslední verze](https://github.com/pesprespes/mnchrome-create/releases/latest) a otevřete ho v Modrinth App.
2. Modrinth App ukáže **Unknown files warning** u tří souborů: `mnchrome-goals`, `mnchrome-spawners` a `mnchrome-tweaks`. Zvolte **Install anyway**.

Jsou to vlastní mody tohoto modpacku a nejsou nahrané na Modrinthu, proto je aplikace nezná. Obsahují jen data (recepty, loot, advancementy), žádný kód. Zdroj je ve složkách `goals/`, `spawner-treasure/` a `tweaks/`. Instalujte jen soubor stažený z tohoto GitHubu.

## Automatické aktualizace (Modrinth App)

1. Do složky instance dej [packwiz-installer-bootstrap.jar](https://github.com/packwiz/packwiz-installer-bootstrap/releases).
2. V nastavení instance vlož jako Pre-launch:

   ```text
   java -jar packwiz-installer-bootstrap.jar https://raw.githubusercontent.com/pesprespes/mnchrome-create/main/pack/pack.toml
   ```

## Nová verze

1. Uprav `tools/mods.txt`.
2. `tools/resolve.ps1` najde verze a závislosti (vždy nejnovější, pokud nejsou připnuté).
3. `tools/build.ps1 -Version X.Y.Z` sestaví `.mrpack` a vlastní mody do `dist/`.
4. `tools/export-packwiz.ps1 -Version X.Y.Z` přepíše `pack/`.
5. Commit a push. Hráčům se pack aktualizuje při dalším spuštění.
