# ION TAILS – Dynamic Dice Engine
## Regolamento candidato v1, 7 dicembre 2026
Documento di progetto per il playtest, non modifica al gioco pubblicato.
### 1. Compatibilità
Il modello attuale usa L=3, R=3, B=3. Velocità base L+R−B, extra applicato solo se positiva. Deriva R−L, positiva a destra. Le correzioni di pendenza (+1 ogni 3 in discesa, −3 in salita), vento, sabbia, vetro, collisioni, bonus per motori uguali, limiti delle curve, arrivo e danni restano quelle di SledGame. Il dado 6 assegnato alla guida vale 5, mentre per gadget/accumulo rimane 6. Non aumentare i limiti delle curve o la scala delle tessere.
### 2. Circuito energetico
Ogni dado ha identità e si trova in una sola zona: riserva, guida (tre slot), pool attivo, accumulatore, raffreddamento. Tre dadi iniziali sui motori/frizione 3/3/3. I tre valori restano finché sostituiti; le unità fisiche escono dalla riserva solo per una sostituzione, e quella sostituita ritorna a fine giro. I dadi inutilizzati ritornano alla riserva a fine turno. Non si pescano carte, non esiste più una scorta gadget per gara.
A inizio giro si recuperano i dadi scaduti e, per l'Ionico, uno fra quelli ancora bloccati. Recuperare un dado accumulato è gratuito: il suo valore è già noto e non conta nella generazione. Si tirano min(generazione - danni interi - penalità, capacità - 3 - bloccati - accumulati), minimo zero. Penalità=1 se nel giro precedente si è tamponato o finito in spaccatura o officina (approssimazione di test per il divieto di pescare). Dadi conservati e tirati formano il pool.
La distribuzione è condivisa tra guida e gadget: ogni dado assegnato costa una unità del limite, anche se accumulato nel turno precedente. La guida è opzionale (0–3 slot); per aggiornare più slot nello stesso turno i valori nuovi devono essere uguali. Il motore Stabile consente anche due motori con valori consecutivi (differenza 1), ma non il freno. Il valore 6 equivale a 5 per questa verifica.
In programmazione si assegnano simultaneamente i dadi, senza riutilizzare lo stesso dado; prima della conferma si può cambiare idea. Si dichiarano gadget, livello e bersaglio, poi tutti rivelano le scelte secondo la modalità esistente. L'arpione si risolve prima del movimento, il resto secondo le tempistiche originali. Il giocatore può scegliere meno dadi rispetto al massimo; nel test CPU tira sempre il massimo. A fine turno i dadi dei gadget con cooldown C tornano disponibili all'inizio del turno T+C+1. C=0: tornano in riserva a fine turno. Accumulare fino al limite della batteria con valore invariato, senza usare distribuzione. Non sono ammessi dadi duplicati o riutilizzati. Non è obbligatorio cambiare la guida se il pool è vuoto.
### 3. Componenti
| Telaio (vecchio eng) | costo | generazione | distribuzione |
|---|---:|---:|---:|
| Economico | 0 | 4 | 3 |
| Bilanciato | 1 | 5 | 4 |
| Turbo | 4 | 6 | 5 |
| Scafo | costo | danni interi alla distruzione | penalità generazione |
| Leggero | 0 | 4 | -1/danno |
| Medio | 2 | 5 | -1/danno |
| Pesante | 4 | 6 | -1/danno |
Regola di danni del candidato: ogni danno intero riduce generazione di uno (anche il primo sul pesante: eccezione legacy rimossa in simulazione).
| Motore (coppia, vecchio mt) | costo | effetto DDE |
|---|---:|---|
| Normale | 0 | nessun bonus |
| Stabile (sincronizzatore) | 2 | possibilità di aggiornare L e R con valori consecutivi |
| Agile (convertitore) | 2 | incrementa di 1 fino a 6 il minore dei dadi in pool; CPU applica automaticamente |
| Potente (acceleratore) | 2 | +1 generazione, nessun bonus velocità/deriva legacy |
| Ionico (recuperatore) | 2 | recupera anticipatamente un dado ancora in cooldown, il primo inserito |
| Batteria | costo | dadi totali, inclusi 3 sulla guida | accumulo |
| Piccola | 0 | 8 | 1 |
| Media | 2 | 9 | 1 |
| Grande | 4 | 11 | 2 |
Costo dei gadget 1 ciascuno. Manteniamo il tetto 15 crediti. Nessun costo per il modello grafico. Componenti nuovi e legacy non si sommano.
### 4. Tutti i 18 gadget
I livelli 1/2/3 richiedono rispettivamente 1/2/3 dadi ammissibili del medesimo gadget, non necessariamente uguali. Tutti occupano distribuzione. Nelle varianti 1 e 2, arpione e onda d'urto sono limitati a livello 1. Le altre righe mantengono le funzioni implementate in SledGame.GADGETS.
| Chiave | Gadget | Facce | Cooldown | Livelli ed effetto originale |
|---|---|---|---:|---|
| sn | Cecchino | 4–6 | 2 | Mira 55/80/95%, mezzo danno ai livelli 1/2 e 1 danno al 3, modificatori esistenti |
| mi | Mine | 1–3 | 1 | 1/2/3 mine, mezzo danno ciascuna |
| ms | Missile | 4–6 | 2 | Gittata 5/7/10, mezzo danno |
| em | Impulso EMP | 2/4/6 | 2 | Spegne difese entro 1/2/3 caselle |
| sc | Scia di sabbia | 1–3 | 1 | Cono da 1/2/3 file |
| rf | Raffica ionica | 3–6 | 2 | Fino a 1/2/3 bersagli davanti entro 6, mezzo danno ciascuno |
| sh | Scudo | qualsiasi | 1 | Mira cecchini −40/80/100%; parata missili 20/40/60%; blocca raffica |
| ra | Radar | 2/4/6 | 0 | Raggio 6/12/24 |
| cm | CME | 1/3/5 | 1 | Devia 1/2 corsie o fa esplodere il missile contro il tiratore |
| ec | Esca olografica | 1/6 | 1 | Assorbe missile / anche cecchini / regge due missili |
| nb | Nanobot | 1–3 | 2 | Ripara mezzo/uno/uno e mezzo danni |
| an | Campo di distorsione | 2/4/6 | 1 | Immunità arpione/onda; aggiunge deflettore; aggiunge EMP |
| bo | Postbruciatore | 5/6 | 1 | +2/+3/+4 velocità |
| ho | Arpione | 5/6 | 3 | Tira indietro di 2 caselle il bersaglio davanti, fino a 6 passi. Livello 1 soltanto |
| bl | Onda d'urto | 2 | 3 | Spinge di una corsia entro 1 casella. Livello 1 soltanto |
| st | Stabilizzatori | 1–3 | 0 | +1/+2/+3 al limite curva |
| sa | Salto gravitazionale | 4–6 | 1 | Scavalca navette / anche mine / anche sabbia |
| df | Deflettore inerziale | 1–3 | 0 | Evita danni da navetta / anche bordo / spinge altra navetta e le infligge 1 danno |
Nella baseline ho accetta 3–6, bl 2–4, entrambi cooldown 2 e livelli 1–3. La correzione modifica solo queste due righe.
### 5. Configurazioni del test (non tutti gli abbinamenti)
| Profilo | Scafo | Telaio | Motore | Batteria | Gadget | Crediti |
|---|---|---|---|---|---|---:|
| Standard | Medio | Bilanciato | Normale | Media | sn mi ms sh ra cm bo st df | 14 |
| Sprinter | Leggero | Turbo | Potente | Media | bo st sa sh df ra cm | 15 |
| Tecnico | Medio | Bilanciato | Stabile | Media | st df sa ho sh nb ra | 14 |
| Predatore | Leggero | Bilanciato | Normale | Grande | sn mi ms em sc rf ho bl | 13 |
| Endurance | Pesante | Economico | Ionico | Media | sh cm ec nb an ra st | 15 |
| Agile | Leggero | Bilanciato | Agile | Media | bo st sa df ec sc bl nb an | 14 |
Il costo non speso è un limite del confronto, non un bonus.
Nella variante 2, lo Standard presenta i gadget sn mi ms sh ho sa bo st df nb, al costo di 15 crediti. Gli altri cinque profili non cambiano.
### 6. Espansione strategica da validare separatamente (non fa parte delle gare)
Per rendere ancora più differenziati i gadget, sostituire in una seconda fase il requisito numerico dei livelli superiori con ricette. Es.: missile livello 2 coppia identica; EMP livello 2 somma 8 di due pari; scia livello 2 due diversi bassi; raffica livello 3 sequenza 3–4–5 o 4–5–6; nanobot livello 2 somma 4; scudo livello 2 coppia; CME livello 2 dispari diversi; stabilizzatori livello 2 due valori consecutivi. Evitare di cambiare insieme tutti i 18 gadget: verificare un gruppo per volta.
Ulteriore modulo opzionale: condensatore (accumula su gadget un dado intermedio per massimo 2 turni); multiplex (due valori distinti tra motori e freno pagando un dado 6 extra); dissipatore (rinuncia a 1 assegnazione per recuperare un dado bloccato); sovraccarico (una sola volta per turno, rinuncia a un dado, bloccandolo per due turni, per ritirare fino a 2 altri dadi). Queste opzioni sono candidate, non bilanciate e non devono entrare automaticamente nella prima implementazione.
### 7. Piano di integrazione
1. Nuovo DiceEngine.gd indipendente: seed deterministico, identità dadi, transazioni validate e annullabili. Nessun effetto secondario durante preview.
2. SledGame: adattatore dice_to_pending; mat_after e compute_outs rimangono invariati. Nuovo campo dice_state nel Player; evitare di chiamare draw_up e ai_discard in modalità DDE. Gadget: usa gli effetti già presenti con allocazione validata e livello derivato dalle facce, non da energia.
3. Interfaccia: cockpit con guida persistente, pool, riserva, accumulo, cooldown C1–C3. Selezione via tap; evidenziare slot compatibili e spesa di distribuzione. Anteprima della traiettoria e annulla fino a conferma. Dadi con ID e valore numerico più colore; icone distinguibili senza colore.
4. Officina: mantenere i modelli e i 15 crediti, aggiungere schema versionato, migrazione non distruttiva da eng/mt/bat e separazione delle configurazioni legacy.
5. Firebase e replay: versione regole nel lobby; seme distinto per giocatore/giro per i dadi, separato dall'RNG degli effetti; log dei dadi e delle scelte, inclusi identificativi, verifica su ogni client; hash dopo ogni turno. Una stanza non deve mischiare modalità carte e dadi.
6. Test di integrazione: parità calcolo L/R/B, deriva destra/sinistra, pareggio, curve, vento, ostacoli, scudi/EMP/CME, rilascio C0/1/2/3, conservazione, danni, rete e replay. Non pubblicare su Pages prima delle prove e dell'approvazione del proprietario.
