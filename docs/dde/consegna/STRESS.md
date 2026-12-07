# Stress energetico C++ — dati effettivamente disponibili

Compilazione: `g++ -O3 -std=c++17 stress.cpp -o stress && ./stress > reproduced.csv`.
CSV originale: 5.808 righe di dati, 864.000 sequenze, 17.280.000 turni (20 per sequenza). Coppie: 153 × 16 condizioni × 200 sequenze = 489.600; terne: 816 × 4 condizioni × 100 = 326.400; sei gruppi estremi × 16 × 500 = 48.000. Totale 864.000. Coppie con cap9, terne/gruppi cap11; non è un fattoriale completo. Gen5, dist4 fissi, 3 dadi guida riservati, nessun danno. Motore normale/Ionico, CD dispositivo off/on, priorità guida/gadget, L1 o greedy livello massimo (terne solo L1 e priorità gadget). Semi 48127+r riutilizzati tra condizioni. `usageN` = attivazioni:dadi consumati, nell'ordine degli ID della combo. `all_active` = turni con tutti i gadget della combo attivati; `dry` = turni con <=1 dado nuovo; `drive_dice` = assegnazioni guida, non movimento. Le righe più corte del CSV hanno colonne usage mancanti intenzionalmente.

Limiti: non simula pista, bersagli, danni, guida persistente effettiva, traiettorie, vincitori, costi build, effetti o opportunità di attivazione. Usa greedy, rotazione priorità e rng()%6; non è engine di produzione. Non valida livelli individualmente (max_level cerca il massimo, non forza L2/L3). Non dimostra che un gadget sia dominante. Il precedente stress da 612.000 sequenze / 12.240.000 turni è stato riferito in chat, ma non abbiamo qui i suoi sorgenti/log separati: non sommarlo come evidenza verificata. I risultati del C++ allegato sono riproducibili.

## Estratto verificabile: coppie cap9, Ionico, priorità gadget, L1

| Coppia | V2 tutti attivi | V3 tutti attivi |
|---|---:|---:|
| rf+sh | 97.03% | 50.00% |
| sh+nb | 92.92% | 49.75% |
| ms+em | 68.42% | 19.05% |
| ho+bl | 33.27% | 11.62% |
| bo+ho | 45.92% | 24.80% |
| bo+st | 88.58% | 88.58% |
| st+df | 84.60% | 84.60% |

## Gruppi estremi: cap11, Ionico, priorità gadget, L1

| Gruppo | V2 attivazioni/turno | V3 |
|---|---:|---:|
| bo+st+df+sa | 3.722 | 3.722 |
| sh+nb+cm+ec+an | 3.814 | 3.744 |
| em+ms+sn+rf | 2.597 | 2.047 |
| ho+bl+mi+sc | 2.635 | 2.295 |
| st+df+sa | 2.852 | 2.852 |
| rf+sh+nb | 2.873 | 2.871 | 2.000 | 1.998 |
