# ION TAILS 2.0 — Mandato per Claude Code

Sei il responsabile tecnico del progetto ION TAILS. Il proprietario è Stefano. Leggi integralmente questo documento, SPECIFICA.md, dde/REGOLAMENTO.md, dde/README.md, dde/RAPPORTO.md e stress/README.md prima di modificare codice. I file allegati sono materiale di ricerca e non sostituiscono il repository.

## Obiettivo
Evolvere ION TAILS da racing game ispirato a Snow Tails con carte a racing game con motore energetico a dadi, costruzione asimmetrica degli sgusci, gadget fisicamente montati e gestione di energia persistente. Mantenere anche la modalità classica. Il gioco deve essere comprensibile, visivamente ricco e giocabile con mouse e touch, senza trasformare la gara in un foglio di calcolo.

## Repository e protezione
- https://github.com/Tannoiser2/Ion-Tails ; sito https://tannoiser2.github.io/Ion-Tails/
- Commit di riferimento dei test: 78e1c324c17c0b0f54e745c0f7deb9091a15637b. Verifica HEAD attuale, stato locale e versione Godot; non sovrascrivere modifiche del proprietario. I test precedenti usavano Godot 4.7.2.
- Crea ramo `dynamic-dice-engine` dal ramo appropriato dopo audit. Non modificare main, non fare merge, non pubblicare Pages, non scrivere su Firebase di produzione senza approvazione esplicita. Usa emulatori/ambienti separati. Non committare segreti o credenziali.
- Mantieni asset, piste, editor, movimento, effetti gadget e grafica esistenti ove compatibili. Non ricostruire il progetto da zero. Non inventare nomi di file o API: verifica il codice.

## Esecuzione a fasi
1. Audit repository: mappa scene, script, dati, asset, officina, UI, AI, Firebase, test e regole originali. Confronta la specifica con codice e segnala discrepanze. Esegui test legacy. Riproduci almeno un lotto DDE e stress C++ prima di cambiare regole. Crea una tabella decisioni con stato confermato/candidato/aperto.
2. Implementa un DiceEngine indipendente, testabile headless, con stato serializzabile, seed, ID dadi, transazioni reversibili e validazione. V2 baseline e V3 sperimentale configurabili; non confondere cooldown dado e dispositivo. Test unitari e property-based. Usa la stessa implementazione per UI, AI e simulatore.
3. Realizza Dice Lab completo e multi-turno, non una demo statica. Usa gli asset originali dello sguscio, motori trainanti anteriori, scafo posteriore, batteria e gadget ai punti di attacco. Drag & drop e tap-to-assign, anteprima, annulla, conferma, ciclo energetico animato. Tutti i 18 gadget, configurazioni, danni, bersagli di prova e log. Mostra contabilità dei dadi e limiti. Presenta screenshot reali e test al proprietario; chiedi approvazione prima dell'integrazione con la gara.
4. Dopo approvazione: officina modulare con anteprima e budget; adattatore alla gara esistente; conserva modalità classica. UI pista/console, avversari e bersagli. Test di parità con movimento legacy. Non introdurre modalità simultanea se non già supportata: eventuale nuova modalità separata e approvata.
5. Dopo integrazione: AI con più politiche e ottimizzazione congiunta, almeno 100.000 nuove gare complete documentate, test mirati dei gadget rari, analisi causale a parità di budget, V2/V3 e iterazioni di bilanciamento. Presenta risultati e proposta di regolamento, non dichiarare equilibrio definitivo prima dei dati e playtest.
6. Dopo approvazione: multiplayer versionato, replay, test WebGL2 e touch, migrazione non distruttiva, build di staging e verifica. Pubblicazione solo dopo consenso.

## Modalità operativa
Lavora concretamente nel repo, non limitarti a descrivere il piano. Procedi con audit, engine e Dice Lab senza attendere conferme su dettagli reversibili; documenta assunzioni e chiedi solo per decisioni irreversibili o ambiguità sostanziali. Fermati ai gate di approvazione sopra. Non affermare di aver eseguito test che non hai eseguito. Per ogni fase consegna diff, commit, comandi riproducibili, test pass/fail, screenshot se applicabili, limiti e prossimi passi. Se mancano Godot o asset, segnala il blocco e non sostituire gare vere con un modello energetico. Mantieni un file di stato nel ramo di lavoro per riprendere la sessione.

Inizia ora dall'audit e dalle fasi 1–3. Non pubblicare nulla.
