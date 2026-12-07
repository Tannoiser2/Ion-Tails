# ION TAILS 2.0 — Specifica consolidata

## Stato e precedenza
Il regolamento dettagliato in `dde/REGOLAMENTO.md` è la base V2 (il titolo storico v1 non coincide con il nome della variante finale). La V2 è un candidato, non una certificazione. La V3 aggiunge solo cooldown del dispositivo, da verificare. In caso di conflitto tra testo e implementazione, documentare la differenza, riprodurre i test e non cambiare silenziosamente le regole. La priorità è preservare il movimento e gli effetti originali. Nessun nuovo modulo elettronico nella prima release.

## Motore energetico
- Capacità fisica N, tre dadi persistenti L/R/B inizialmente 3/3/3. Ogni ID è unico e appartiene esattamente a una zona: riserva, guida, pool, accumulo, cooldown; durante programmazione usare transazioni provvisorie, non duplicare ID. I dadi sostituiti e quelli inutilizzati ritornano in riserva a fine turno. C0 torna a fine turno; C1–C3 si sbloccano all'inizio di T+C+1. Visualizzare i turni completi ancora da saltare, non confondere con il numero di avanzamenti fino al rilascio.
- Inizio turno: rilascio scaduti, Ionico recupera il primo ancora bloccato; recupera accumulati a valore invariato; tira max(0,min(generazione − danni interi − penalità precedente, capacità − 3 − cooldown − accumulati)). Penalità candidata 1 per tamponamento/spaccatura/officina del turno precedente; verificare eventi legacy. Danni frazionari non riducono generazione finché non raggiungono un intero. Agile aumenta il dado minore di 1 fino a 6; definire tie-break deterministico.
- Distribuzione comune: ogni dado di guida o gadget consuma uno slot; accumulo gratuito. Guida opzionale 0–3 sostituzioni; valori nuovi uguali dopo conversione 6→5. Stabile consente anche due motori consecutivi, non freno; chiarire e testare il caso tre slot. 6 resta 6 per gadget e accumulo. Velocità base max(0,L+R−B), deriva R−L, positiva a destra; bonus, terreno, curve e movimento originali non cambiano. Il postbruciatore segue le condizioni legacy, non altera la formula base.
- Conferma atomica, nessuna modifica a stato autorevole durante preview; annulla e riassegna prima della conferma. Un gadget attivato per turno al livello scelto (1/2/3 dadi ammissibili), ho/bl solo L1. Bersagli ed effetti secondo legacy; verificare ordine, validità, interazioni e consumo quando manca il bersaglio. Non consumare per preview. Ricarica dispositivo separata e opzionale V3, T+D+1, non accelerata da Ionico. Non introdurre costi legacy cumulativi.

## Componenti e budget
| Categoria | Variante | Costo | Effetto |
|---|---|---:|---|
| Telaio | Economico | 0 | gen4 dist3 |
| | Bilanciato | 1 | gen5 dist4 |
| | Turbo | 4 | gen6 dist5 |
| Scafo | Leggero | 0 | distruzione a 4 danni |
| | Medio | 2 | 5 danni |
| | Pesante | 4 | 6 danni |
| Motore | Normale | 0 | nessuno |
| | Stabile | 2 | valori consecutivi L/R |
| | Agile | 2 | +1 al dado minore |
| | Potente | 2 | +1 generazione |
| | Ionico | 2 | recupero extra |
| Batteria | Piccola | 0 | cap8 accumulo1 |
| | Media | 2 | cap9 accumulo1 |
| | Grande | 4 | cap11 accumulo2 |

Ogni gadget costa 1, budget 15. Il motore è una coppia funzionale. I modelli grafici non cambiano il costo. Nessuna duplicazione dello stesso gadget nella prima versione (decisione proposta da verificare con officina legacy). Non inventare bonus per crediti residui. Preset V2: Standard medio/bilanciato/normale/media sn mi ms sh ho sa bo st df nb (15); Sprinter leggero/turbo/potente/media bo st sa sh df ra cm (15); Tecnico medio/bilanciato/stabile/media st df sa ho sh nb ra (14); Predatore leggero/bilanciato/normale/grande sn mi ms em sc rf ho bl (13); Endurance pesante/economico/ionico/media sh cm ec nb an ra st (15); Agile leggero/bilanciato/agile/media bo st sa df ec sc bl nb an (14).

## Gadget
Effetti per livello: vedere tabella completa nel regolamento allegato, confrontare con SledGame.GADGETS. In particolare verificare distanza dell'arpione L1: il documento storico indica 2 caselle ma va controllato nel codice legacy. Non alterare gli effetti per far coincidere un testo non verificato.

| ID | Nome | Facce | CD dado | CD dispositivo V3 | Liv max |
|---|---|---|---:|---:|---:|
| sn | Cecchino | 4,5,6 | 2 | 0 | 3 |
| mi | Mine | 1,2,3 | 1 | 0 | 3 |
| ms | Missile | 4,5,6 | 2 | 1 | 3 |
| em | EMP | 2,4,6 | 2 | 2 | 3 |
| sc | Scia di sabbia | 1,2,3 | 1 | 0 | 3 |
| rf | Raffica ionica | 3,4,5,6 | 2 | 1 | 3 |
| sh | Scudo | 1–6 | 1 | 0 | 3 |
| ra | Radar | 2,4,6 | 0 | 0 | 3 |
| cm | CME | 1,3,5 | 1 | 0 | 3 |
| ec | Esca olografica | 1,6 | 1 | 0 | 3 |
| nb | Nanobot | 1,2,3 | 2 | 1 | 3 |
| an | Campo di distorsione | 2,4,6 | 1 | 0 | 3 |
| bo | Postbruciatore | 5,6 | 1 | 0 | 3 |
| ho | Arpione | 5,6 | 3 | 2 | 1 |
| bl | Onda d'urto | 2 | 3 | 2 | 1 |
| st | Stabilizzatori | 1,2,3 | 0 | 0 | 3 |
| sa | Salto gravitazionale | 4,5,6 | 1 | 0 | 3 |
| df | Deflettore inerziale | 1,2,3 | 0 | 0 | 3 |

V2: tutti i CD dispositivo sono zero. V0: ho 3–6, bl 2–4, CD dado 2, max3; V1 restringe ho/bl; V2 cambia preset Standard. Non confondere V0/V1/V2 con V3 sperimentale.

## Direzione grafica e UX
La navetta è la plancia, non una collezione di carte. Vista ortogonale dall'alto, motori anteriori trainanti separati e collegati con tubi/telaio allo scafo posteriore. Batteria dietro scafo. Usa modelli/asset originali, render top-down coerenti; non sostituirli con immagini generiche. Gadget visibili fisicamente sui punti di attacco, anche sulla miniatura in gara se leggibili. Postbruciatori/stabilizzatori sui motori, armi su bracci telescopici ove previsto; altri gadget sullo scafo. Audit dei punti di attacco esistenti (progetto precedente prevedeva 12 punti); non inventare collisioni o slot fisici che rendano illegali i preset. Se serve, pannelli esterni con linee di collegamento ai componenti. Niente effetti permanenti nell'asset del gadget: effetti animati solo quando attivo.

Wireframe logico (non dimensioni fisse):
```
┌────────────────────── PISTA / POSIZIONI / GIRO ──────────────────────┐
│                    percorso, anteprima traiettoria                  │
├───────────────┬───────────────────────────┬─────────────────────────┤
│ GADGET ATTACCO│ [MOTORE SX]   [MOTORE DX]  │ GADGET DIFESA/MOVIMENTO  │
│ icona 4–6     │     [dado]       [dado]    │ icona, facce, L1 L2 L3   │
│ slot L1 L2 L3 │         \       /         │ stato e CD dispositivo  │
│ stato / CD    │        [SCAFO/FRENO]       │                         │
│               │       [dado] [BATTERIA]    │                         │
├───────────────┴───────────────────────────┴─────────────────────────┤
│ RISERVA | LANCIO/POOL | ACCUMULO | CD 1 | CD 2 | CD 3 | CONFERMA     │
│ capacità, generazione, distribuzione, danni, velocità, deriva       │
└─────────────────────────────────────────────────────────────────────┘
```
- Desktop 16:9: obiettivo indicativo 65% pista, 35% console espandibile. Dice Lab: console intera, bersagli di prova, configurazione e log. Responsive touch/TV: pulsanti ampi, tap dado e tap slot come alternativa al drag; niente hover obbligatorio. Zoom e pannelli espandibili se molti gadget.
- Dadi leggibili con faccia/pip e numero accessibile, neutri; ID in debug/tooltip. Rosso attacco, blu difesa, giallo movimento, verde accumulo, grigio cooldown; icone e testo oltre al colore. Stato gadget: pronto non caricato, caricato Lx, in ricarica N, disabilitato/EMP; non confondere disponibilità con attivazione. Mostra requisiti, slot effettivi (1 per ho/bl), effetto per livello e CD separati. Dado selezionato evidenzia destinazioni valide; slot incompatibili spiegano il motivo. Rimozione e undo. Conferma disabilitata solo se invalido, consentire passare con guida persistente.
- Flusso animato: recupero → lancio → programmazione → esecuzione → dissipazione; animazioni brevi e saltabili, non governano la logica. Pool, riserva, accumulo e cooldown mostrano tutti i dadi contabilizzati; totale sempre uguale alla capacità. In programmazione mostra vecchi dadi guida in zona transitoria oppure ghost senza doppio conteggio. Velocità/deriva/rotta aggiornate in preview, senza RNG degli effetti.
- Officina genera plancia da loadout, non da preset grafico statico. Budget, cap/gen/dist, integrità, modelli e punti di attacco, salvataggio versionato. Menu GARA (classica/DDE), OFFICINA, EDITOR, REGOLE, DICE LAB (laboratorio). Avversari: miniature, danni, gadget installati, stato ricarica pubblico; dadi non rivelati privati se modalità simultanea approvata. Non cambiare informazione disponibile in legacy senza decisione esplicita.

## Architettura e integrazione
Proposta: DiceEngine.gd (regole pure), catalogo componenti/gadget data-driven, DiceState serializzabile, DiceTransaction, adapter `dice_to_pending`, UI scene/controller separati. Nomi indicativi, adattare alla struttura esistente. `mat_after`, `compute_outs`, `apply_alloc`, `apply_hooks`, `after_move`, `apply_round_blasts`, `check_round_end` sono riferimenti da verificare nel repo. In DDE bypass `draw_up` e `ai_discard`, usa gli effetti originali con livello derivato dai dadi. Conservare vecchio schema `eng/mt/bat` e migrare con versione, senza sovrascrivere loadout classici. RNG dadi separato dagli effetti, seed per giocatore/turno, replay con ID e hash stato, serializzazione stabile. Lobby non mescola modalità/versioni. Nessun nuovo backend obbligatorio prima del Dice Lab.

## Test di accettazione
- Conservazione N ID unici in ogni fase, inclusi danni, C0/1/2/3, sostituzioni, accumulo, Ionico, reset e undo; nessun dado negativo o duplicato. Test 10.000 sequenze casuali valide/invalide e replay deterministico.
- Guida: 3/3/3 iniziale; 4/5/2 → base7 deriva+1; 6→5; valori uguali per sostituzioni multiple; Stabile, Agile, Potente, limite distribuzione e pool vuoto. Parità movimento su curve, vento, pendenza, ostacoli e arrivo con input equivalenti.
- Gadget: tutte le facce 1–6, livelli, cooldown, budget, bersagli validi/invalidi, EMP/scudo/CME/esca, ho/bl L1, nanobot e danni. Test V3 ricarica indipendente da Ionico. Test attivazioni a bersaglio controllato e ordine di risoluzione.
- UI: drag/tap, annulla, conferma, cambio turno, cambio configurazione, tutti i 18 gadget, stati di errore, pool vuoto, touch, ridimensionamento, nessuna sovrapposizione con 10 gadget, screenshot reali. Dice Lab deve consentire almeno 20 turni consecutivi senza reset e mostrare log e contabilità.
- Legacy: test originali, editor, gara classica, salvataggi, nessuna regressione. Multiplayer solo dopo gate: replay deterministico, riconnessione, doppia conferma, version mismatch, test in staging.

## Piano di bilanciamento: almeno 100.000 nuove gare vere
| Fase | Gare target |
|---|---:|
| 18 gadget individuali | 18000 |
| 153 coppie | 30600 |
| combinazioni 3–5 | 20000 |
| configurazioni estreme | 10000 |
| contromisure | 10000 |
| conferma su semi indipendenti | 11400 |

Non è un censimento esaustivo di tutte le build. Distribuire gare sui cinque circuiti nutcracker, bruce, riddler, hobbit, fanmade; rotazione griglia, stessi semi nei confronti, budget uguale (controlli con sostituzione di gadget di pari costo e componenti identici), cinque concorrenti. Politiche AI: guida, aggressione, difesa, gestione energia, adattiva con ricerca congiunta guida/gadget/bersagli e lookahead. Testare anche exploit: motori 5/5 persistenti, freno basso, spam, blocco avversario, recupero Ionico, gadget C0, protezione/riparazione. Separare opportunità di attivazione da attivazioni e colpi. Misurare vittorie/partenze, piazzamenti, tempi, arrivi, timeout, danni, distruzioni, opportunità/usi/effetti per gadget e livello, turni senza guida, energia e cooldown. Intervalli di confidenza per gara/seed, non assumere indipendenza dei piloti nella stessa gara; effetti per circuito, confronto V2/V3 e holdout. Per gadget rari creare scenari mirati e test di contromisure. Registrare configurazione, seed, versione, politica, log e aggregati CSV/JSON; evitare tuning sul set di conferma. Target indicativo 15–25% vittorie a cinque piloti, nessuna dominanza persistente, contromisure reali, nessun gadget obbligatorio. Non forzare identico win rate tra strategie o piste. Correggere una variabile per volta e ripetere test. Le 100k gare sono ancora da eseguire.

Build estreme da testare: Speed Demon bo/st/df/sa; Immortale sh/nb/cm/ec/an; Cacciatore em/ms/sn/rf; Sabotatore ho/bl/mi/sc; Pilota perfetto st/df/sa con Stabile; Reattore infinito rf/sh/nb con Ionico. Varianti a budget uguale e con motori diversi; non presumere che tutte debbano usare Ionico. Priorità movimento (bo/st/df/sa), poi Ionico offensivo, EMP, raffica, nanobot, arpione/onda. I risultati energetici non sono win rate.

## Espansioni future, escluse dalla prima release
Condensatore (mantiene dado su gadget max 2 turni), Multiplexer (dado 6 extra per valori guida diversi), Dissipatore (rinuncia a distribuzione per recupero), Sovraccaricatore (blocca un dado due turni per ritirarne fino a due). Ricette avanzate per gadget nel regolamento. Non implementare automaticamente; richiedono bilanciamento separato. Obiettivo di design indicativo: 30% costruzione, 40% gestione energetica, 30% pilotaggio/tattica; non sono metriche osservate.
