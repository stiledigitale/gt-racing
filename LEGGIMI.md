# GT RACING MOTORSPORT

Gioco di corse simulativo 3D low poly di Christian / **Stile Digitale**. Il gioco è una pagina web (Three.js r128) divisa in moduli; da qui si pubblica online, si costruiscono il file unico e l'app desktop.

## Dove sta tutto
| Cosa | Dove |
|---|---|
| Codice | GitHub **stiledigitale/gt-racing** (branch `main`) |
| Gioco online | **Cloudflare Pages** (account Stile Digitale), progetto `gt-racing` collegato al repository, ramo `main`: nessun comando di build, cartella pubblicata `gioco` → **https://gt-racing.pages.dev** (ogni push su `main` si pubblica da solo) |
| Classifiche e multiplayer | **Supabase**, progetto `stiledigitale_games`, tabelle `gtr_players` e `gtr_times`, canali Realtime `gtr_<CODICE>` |
| App desktop | Pagina **Releases** del repository (versione `desktop-ultima`), costruita da GitHub Actions |
| Anteprima | Artefatto "GT Racing Motorsport" su Claude |

## Cartelle
| Cartella | Cosa contiene |
|---|---|
| `gioco/` | Il gioco pubblicato: `index.html`, `models/` (Rally 7, albero), `img/`, `vendor/supabase.js`, `content/` (moduli) |
| `gioco/content/` | **Moduli di contenuti**: `manifest.json` elenca i pacchetti in `packs/` (auto, piste, modelli 3D) |
| `server/supabase.sql` | Tabelle e funzioni delle classifiche (già applicato) |
| `strumenti/costruisci.py` | Crea il file unico (`dist/`) e la pagina per l'app desktop (`desktop/app/`) |
| `desktop/` | App desktop Electron (`main.js`, `package.json`, icona) |
| `.github/workflows/desktop.yml` | Costruisce da solo Windows .exe, Mac .dmg, Linux .AppImage |

## Aggiornare il gioco
Ogni modifica caricata su GitHub (`main`) va online da sola con Cloudflare in circa un minuto, e GitHub ricostruisce l'app desktop (circa 10 minuti).

## Moduli di contenuti (auto, piste, oggetti 3D)
- Nel gioco: menu → **📦 Contenuti e salvataggi** → «Salva tutto in un file» crea un pacchetto `.json` con auto nuove, regolazioni, piste, modifiche alle piste di serie e modelli 3D.
- Per renderlo parte del gioco: copiare il file in `gioco/content/packs/` e aggiungerlo a `gioco/content/manifest.json` → `{"packs":["content/packs/nome.json"]}`.
- Formato: `{format:'gt-racing-pack', v:1, name, cars, carCfg, tracks, trOv, models}` (modelli in base64).

## Salvataggio online (auto, piste, modelli 3D su tutti i PC)
- Nel gioco: menu → **📦 Contenuti** → **☁ Salvataggio online**: password, poi «Salva online adesso». Con «Salva online da solo» parte anche all'uscita dagli editor.
- Il gioco manda tutto a `/api/salva` del sito; la funzione `functions/api/salva.js` (Cloudflare Pages) lo scrive nel repository in `gioco/content/salvataggio.json`. Cloudflare ripubblica (~1 minuto) e ogni PC che apre il gioco carica la versione più nuova.
- Su Cloudflare (progetto Pages gt-racing → Settings → Variables and Secrets, tipo Secret): `GITHUB_TOKEN` (token GitHub fine-grained, solo repository gt-racing, Contents: Read and write) e `SALVA_PASSWORD`.
- Vince l'ultimo salvataggio; le cancellazioni non si propagano (un'auto tolta su un PC resta sugli altri).

## Classifiche online (Supabase)
- Indirizzo e chiave **publishable** sono in `gioco/index.html` (`GTR`): pubblici per natura. Mai mettere la secret key nel gioco.
- Tabelle chiuse (RLS senza policy): il gioco usa solo `gtr_new_player`, `gtr_set_name`, `gtr_submit_time`, `gtr_leaderboard`. La chiave del giocatore resta solo sul suo dispositivo.
- Si inviano da soli: giro valido più veloce (circuiti) e tempo delle prove speciali, solo quando si migliora il proprio record.
- Controlli: tempo compatibile con la lunghezza (media massima ~330 km/h), un invio ogni 3 secondi, nome 2–14 caratteri ripulito.
- Per spegnere l'online (es. portali): `window.GTR_ONLINE = false;` prima del gioco, oppure Aiuti e impostazioni → Online: Off.
- Supabase gratuito mette in pausa il progetto dopo 7 giorni senza richieste: si riattiva dal pannello.

## Multiplayer online
- Menu → **🌐 Online** → «Crea una stanza» (codice di 5 caratteri, invito con link `?room=CODICE`) o «Entra con un codice». Fino a 8 piloti.
- Chi crea la stanza sceglie pista e giri e dà il via; ognuno corre con l'auto scelta in «Auto e assetto».
- Ogni giocatore simula la sua auto e invia la posizione 12 volte al secondo; le altre auto arrivano con 120 ms di ritardo, interpolate, e sono solide.
- Prova in locale con due finestre dello stesso browser: aggiungere `?net=local` all'indirizzo.

## App desktop
- Pagina Releases → `desktop-ultima`: Windows `GT_Racing_Motorsport_portatile.exe` (senza installazione) o installatore; Mac `.dmg` (la prima volta: tasto destro → Apri); Linux `.AppImage`.
- Funziona anche senza internet (Three.js incluso); classifiche e multiplayer richiedono internet. F11 = schermo intero.

## Per riprendere con Claude
Collega il repository stiledigitale/gt-racing e scrivi: *"Questo è il mio gioco GT Racing Motorsport. Leggi LEGGIMI.md e continuiamo da qui."*
