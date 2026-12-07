# ION TAILS — Risultati di simulazione DDE

7 dicembre 2026 · Commit 78e1c324c17c0b0f54e745c0f7deb9091a15637b

30.000 gare principali (150.000 partenze CPU), più due piloti da 100 e una prova iniziale da 5. Tre gruppi di 10.000, ciascuno su cinque circuiti originali e con cinque navette per gara. Semi non sovrapposti. V0 = baseline; V1 = limiti arpione e onda; V2 = V1 più revisione del preset Standard. Tutti i lotti riportano risultati; nessun errore di script nei log delle gare. Test gadget originale OK, test fanmade 9/9.

| Profilo | V0 vittorie/part. | V1 vittorie/part. | V2 vittorie/part. | V2 arrivi | V2 distrutte |
|---|---:|---:|---:|---:|---:|
| Standard | 8.68% | 11.30% | 17.04% | 98.85% | 0.98% |
| Sprinter | 15.41% | 18.84% | 16.57% | 93.47% | 5.80% |
| Tecnico | 27.61% | 23.42% | 20.23% | 98.99% | 0.92% |
| Predatore | 33.89% | 25.71% | 22.81% | 96.58% | 3.32% |
| Endurance | 16.80% | 19.22% | 20.41% | 99.12% | 0.82% |
| Agile | 17.62% | 21.50% | 22.93% | 97.48% | 2.16% |

| Metrica | V0 | V1 | V2 |
|---|---:|---:|---:|
| Gare | 10000 | 10000 | 10000 |
| Giri medi | 20.94 | 19.56 | 19.78 |
| Timeout a 100 giri | 321 | 129 | 124 |
| Gare senza arrivi | 0 | 0 | 0 |
| Arrivi (%) | 96.68 | 97.86 | 97.42 |
| Distruzioni (%) | 2.66 | 1.88 | 2.33 |

## Attivazioni dei gadget V2

| Gadget | Attivazioni |
|---|---:|
| ho | 93,440 |
| sh | 72,545 |
| sa | 47,438 |
| an | 41,096 |
| bl | 38,205 |
| nb | 32,674 |
| bo | 20,452 |
| sc | 18,028 |
| st | 10,984 |
| sn | 10,607 |
| df | 9,343 |
| mi | 6,403 |
| ra | 3,033 |
| ms | 3,017 |
| rf | 1,879 |
| em | 424 |
| ec | 304 |
| cm | 78 |

L’arpione resta molto frequente, ma il suo livello è limitato e il divario vittorie è rientrato nell’intervallo obiettivo 15–25%. CME, esca, EMP, raffica e missile sono poco usati dalla CPU; non concludere che siano inutili o che il singolo gadget sia bilanciato. V2 è un candidato di implementazione, non una certificazione dell’equilibrio di qualunque configurazione possibile. Non è stata verificata la UI pubblicata a causa del requisito WebGL2 del browser remoto. Non sono stati modificati main, Pages, Firebase o gli asset.

## Considerazioni
Sprinter ha zero turni con 0–1 dado nuovo, ma è quello con più distruzioni: è un archetipo fragile e veloce. Endurance è quello più affidabile. Standard è competitivo dopo il cambio di gadget. La variabilità tra modelli è scesa da 25,21 a 6,36 punti percentuali, target 20% di vittorie in gare di cinque. Non è necessario ritoccare velocità o geometria.

Il rapporto completo di regole è in REGOLAMENTO.md; summary CSV/JSON e log per lotto permettono di ricontrollare tutti i risultati. Il simulatore non sostituisce un playtest umano e non testa ogni combinazione di officina né la modalità simultanea.
