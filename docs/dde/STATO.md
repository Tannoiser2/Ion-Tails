# ION TAILS 2.0 - Dynamic Dice Engine: stato del lavoro

Ramo `dynamic-dice-engine`, nato da `main` al commit `78e1c32` (lo stesso dei test storici).
`main`, GitHub Pages e Firebase non sono stati toccati. La gara classica con le carte è intatta.
Ultimo aggiornamento: 8 dicembre 2026. Godot 4.7 stabile (lo stesso del workflow `pages.yml`).

## Dove siamo
| Fase del mandato | Stato |
|---|---|
| 1. Audit, test legacy, lotto DDE e stress riprodotti | fatto |
| 2. DiceEngine indipendente con test | fatto |
| 3. Dice Lab giocabile | fatto, **in attesa dell'approvazione di Stefano** |
| 4a. Gara di prova in pista col motore a dadi (chiesta da Stefano l'8/12 per provare meglio) | fatta: una persona contro quattro CPU, su questo dispositivo |
| 4b. Officina modulare DDE, integrazione definitiva nella gara | non iniziata (dopo l'approvazione) |
| 5. CPU, 100.000 gare, bilanciamento | non iniziata |
| 6. Multiplayer, staging, pubblicazione | non iniziata |

## Cosa c'è di nuovo nel ramo
- `scripts/dde/dice_catalog.gd` - dati: telai, scafi, motori, batterie, 18 gadget (facce, ricariche, livelli), modelli V2, varianti V2/V3.
- `scripts/dde/dice_engine.gd` - regole pure, senza grafica: stato in JSON, seme, dadi con identità, piano provvisorio, conferma atomica, impronta dello stato.
- `scripts/dde/dice_bench.gd` - banco prova del laboratorio: due droni bersaglio, effetti ridotti con le cifre di SledGame.
- `scripts/dde/die_view.gd`, `scripts/dde/dice_lab.gd`, `scenes/dice_lab.tscn` - il Dice Lab.
- `scripts/dde/dice_race.gd` - adattatore fra dadi e SledGame: lancio, CPU del simulatore storico, conferma della persona, penalità. `scripts/dde/dice_console.gd` - la plancia dei dadi nel pannello accanto alla pista.
- `main.gd`: `start_dde_race` e una diramazione `dde != null` nel giro (programmazione al posto della fase gadget, movimento senza carte). Con `dde == null` il codice della gara classica è quello di prima.
- Ritocchi minimi al gioco esistente: `modular_pod.gd` (+ dizionario `mounts` con i punti di aggancio), `home_menu.gd` (+ tasto «Dice Lab» in alto a sinistra), `main.gd` (+ `show_dicelab`).
- `docs/dde/consegna/` - specifica, regolamento, rapporto, simulatore storico e log del lotto V2 n.0 dal passaggio di consegne.

## Come provarlo
Aprire il progetto con Godot 4.7 sul ramo `dynamic-dice-engine`, avviare il gioco e toccare **Dice Lab** in alto a sinistra nella pagina iniziale (oppure avviare la scena `scenes/dice_lab.tscn`).
Tocca un dado e poi la destinazione, oppure trascinalo; un tocco su un dado già assegnato lo riporta nel lancio. Toccando una scheda senza dado scelto si leggono facce, ricarica ed effetti per livello.

## Gara di prova in pista
Dal Dice Lab, tasto **Gara in pista**: parte una gara sulla pista scelta nel menu «Gara», con la navetta montata nel laboratorio (rosso) contro quattro CPU coi modelli V2.
Ogni giro: tutti programmano i dadi (le CPU subito, la persona dalla console: guida, gadget, accumulo, bersaglio del cecchino), poi gli arpioni, poi le navette si muovono in ordine di gara con la guida programmata; se gli arrivi possibili sono più d'uno la persona tocca la casella sulla pista. Mentre si programma, velocità e deriva in alto seguono i dadi messi sulla guida e il tasto «Percorsi» mostra dove si può arrivare.
Solo su questo dispositivo e con una persona sola: niente online, niente variante simultanea, niente Gran Tour.

## Test (comandi riproducibili)
| Comando | Esito 7/12/2026 |
|---|---|
| `godot --headless --path . -s res://tests/dde_engine_test.gd -- 10000` | OK: 10.449 controlli, 0 falliti (10.000 sequenze casuali, 79.620 turni, 15.980 piani guasti rifiutati) |
| `godot --headless --path . -s res://tests/dde_engine_parity.gd -- 250 40000 docs/dde/consegna/lotto_V2_0.log` (percorso assoluto del log) | OK: 250 gare vere, risultato identico carattere per carattere al log storico |
| `godot --headless --path . -s res://tests/dde_lab_play.gd` | OK: 116.184 controlli, 0 falliti (25 turni di fila, 18 gadget, trascinamenti, errori, 7 formati di schermo) |
| `godot --headless --path . -s res://tests/dde_race_logic.gd -- 30` | OK: 30 gare complete con una «persona» che programma a caso, oltre 10.000 controlli, 0 falliti |
| `xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tests/dde_race_shots.gd -- gara 60` | OK: gara intera dal Dice Lab alla classifica (16 giri) con tocchi veri sulla finestra; anche 960x720 e 720x1280 per un giro |
| Gara classica con le carte avviata da `main` dopo le modifiche | OK: fasi partenza, gadget, carte; `dde` nullo; cinque carte in mano |
| `xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tests/dde_lab_shots.gd -- land Standard` | OK: screenshot veri in `/tmp/shots` |
| `xvfb-run godot --path . --rendering-driver opengl3 -s res://tests/dde_menu_shot.gd` | OK: apertura dal menu, tocchi e trascinamento passando dalla finestra |
| `tests/gadget_check.gd`, `tests/fan_rules.gd`, `tests/drift_dir.gd`, `tests/drift_persist.gd`, `tests/run_ai.gd` | OK come su `main` |
| `tests/energy_ai.gd` | **già rotto su `main`**: chiama `apply_siphons`, che in SledGame non esiste più. Non l'ho toccato |
| Lotto storico V2 n.0 con `dde_sim.gd` originale (250 gare) | riprodotto identico |
| Stress C++ (`stress.cpp`, 864.000 sequenze) | riprodotto: CSV identico byte per byte |

`tools/controlla_glifi.py` passa; in più ho controllato tutte le scritte di `scripts/dde/` (anche in maiuscolo) contro Exo 2 600/800/900. Nell'interfaccia non ci sono simboli Unicode: frecce e pallini sono disegnati.

## Audit: come è fatto il gioco oggi
- `scripts/game.gd` (SledGame): regole, movimento (`mat_after`, `base_speed`, `effective_speed`, `effective_drift`, `compute_outs`, `after_move`), gadget a punti (`GADGETS`, `apply_alloc`, `apply_hooks`, `_gadgets_after_move`, `apply_round_blasts`), CPU (`ai_score`, `ai_alloc`).
- `scripts/main.gd`: scena unica, menu a pagine (`_page`, `show_menu`), fase dei gadget, online. `scripts/home_menu.gd`: pagina iniziale disegnata.
- `scripts/ship_build.gd` + `scripts/workshop.gd`: officina a 15 crediti, schema `{hull, eng, mt, bat, g}`. `scripts/modular_pod.gd`: sguscio modulare dai GLB di `assets/pod/` e da `layout.json`.
- `scripts/net.gd` + `firebase/`: stanze e galleria. `tests/`: una novantina di script, quasi tutti prove a mano o screenshot.
- Pubblicazione: `pages.yml` parte solo a mano o con `[pubblica]` in un commit su `main`. Un push su questo ramo non pubblica nulla.

## Differenze fra specifica e codice
| Tema | Specifica / regolamento | Codice legacy | Come ho fatto |
|---|---|---|---|
| Arpione L1 | «2 caselle, da verificare» | `apply_hooks`: tira indietro fino a 2 caselle | confermato 2 |
| Arpione e onda oltre L1 | solo L1 | arrivano a L3 (`LEVEL_CAP` vuoto) | L1 nel motore a dadi; il legacy resta com'è |
| Motori | effetti nuovi (consecutivi, +1 dado, +1 generazione, recupero) | effetti legacy su deriva, curve, velocità, punti | nel DDE valgono solo i nuovi, come nel simulatore (`p.motor = 0`) |
| Scafo pesante | ogni danno intero toglie generazione | il primo danno non toglie carte | regola nuova, eccezione legacy tolta come nel simulatore |
| Punti di aggancio | «12 nel progetto precedente» | 10 slot (6 scafo, 4 batteria) + postbruciatore in coda | tutti i modelli V2 ci stanno (al massimo 10 gadget) |
| Posto dei gadget | postbruciatori e stabilizzatori sui motori | il postbruciatore è in coda, gli altri sugli slot in ordine | non ho spostato nulla: è una scelta grafica dell'officina (fase 4) |
| Modelli | 6 modelli V2 | `ShipBuild.PRESETS` ha i 6 classici, diversi | i modelli V2 stanno in `DiceCatalog.PRESETS`, i classici restano |
| LEGGIMI | arpione 1/2 caselle, 10 gadget | codice più avanti del testo | fa fede il codice |

## Decisioni
| Decisione | Stato |
|---|---|
| Regole V2 del regolamento (lancio, distribuzione comune, accumulo gratuito, ricarica T+C+1) | confermato: parità col simulatore storico |
| Il 6 sulla guida diventa 5 alla conferma; in lancio, accumulo e gadget resta 6 | confermato |
| Stabile: consecutivi solo se si cambiano esattamente i due motori; con tre slot, tutti uguali | candidato (come simulatore e prototipo HTML) |
| Agile: +1 al primo dei dadi più bassi nell'ordine del lancio, accumulati per primi | candidato (è lo spareggio del simulatore) |
| Ionico: libera il dado entrato per primo fra quelli ancora in ricarica, dopo i rilasci normali | confermato |
| Più gadget nello stesso turno, ognuno una volta al livello scelto | confermato (simulatore e stress) |
| Penalità di 1 al lancio dopo tamponamento, spaccatura, officina | candidato (nel laboratorio è un interruttore) |
| V3: ricarica del dispositivo T+D+1, non accorciata dall'Ionico | candidato, sperimentale, non validato in gara |
| Generatore dei dadi separato: dipende solo da seme e turno | candidato (in gara servirà il seme per giocatore) |
| Nessun doppione dello stesso gadget | candidato |
| Slot di guida nel laboratorio accanto ai motori e al muso, non sopra i modelli | aperto: scelta grafica da approvare |
| Mira del cecchino sul banco: bersaglio a velocità 4 accanto alla parete | solo per il banco prova |

## Limiti di questa versione
- Il banco prova non è la pista: niente traiettorie, curve, vento. I bersagli sono due droni fermi; l'ordine degli effetti sul banco (arpione, EMP, cecchino, missile, raffica, mine e scia, nanobot, onda) è una semplificazione.
- Su finestre quasi quadrate e piccole (sotto 900 di larghezza logica e meno alte di un iPad in verticale) con tutti i 18 gadget le schede diventano molto basse: non si sovrappongono, ma si leggono male.
- La scelta di tirare meno dadi del massimo non è ancora nell'interfaccia (il regolamento la consente).
- Console di gara su iPad in orizzontale: con dieci gadget le schede sono basse e i dadi negli slot piccoli (si tocca tutta la scheda, ma si leggono a fatica).
- In gara la persona non può ancora tirare meno dadi né cambiare programmazione dopo la conferma; i gadget attivati si vedono accesi sulla console ma il dado va subito in ricarica.
- Nessuna build web di prova: gli screenshot vengono da Godot su Linux con rendering software.
- Le animazioni sono spostamenti e lancio dei dadi; nessun effetto 3D dei gadget sul ponte.

## Prossimi passi (dopo l'approvazione del Dice Lab)
1. Officina DDE: plancia generata dal loadout, budget, schema versionato accanto a `eng/mt/bat`.
2. Gara DDE dal menu «Gara» (scelta di pista, colori e navette), più persone sullo stesso dispositivo, online.
3. Scelta di tirare meno dadi, replay e classifica con i dati dei dadi.
4. CPU con più politiche e piano delle 100.000 gare.
