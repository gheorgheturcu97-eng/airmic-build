# Protocol de testare — iPhone fizic + boxă JBL

Pașii 5, 6 și 8 din plan cer hardware real. Aplicația are instrumente încorporate pentru ei: testul de latență și ecranul **SESSION DIAGNOSTICS**.

## A. Pregătire

- [ ] Boxa JBL încărcată, împerecheată în *Settings → Bluetooth*.
- [ ] Volumul boxei la ~50%, volumul iPhone la ~70%.
- [ ] Boxa la 1–2 m de iPhone, **în fața** vorbitorului (iPhone-ul cu spatele spre boxă).

## B. Flux audio de bază

| # | Pas | Rezultat așteptat |
|---|---|---|
| 1 | Pornește aplicația cu boxa oprită | Card „No speaker connected”, punct roșu pulsant, buton microfon gri cu contur portocaliu |
| 2 | Apasă microfonul | Banner „NO SPEAKER CONNECTED” + se deschide pagina de conexiune |
| 3 | Pornește boxa | Banner verde „SPEAKER CONNECTED”, card cu numele boxei, „CONNECTED · BLUETOOTH · A2DP” |
| 4 | Apasă microfonul (prima dată) | Cerere de permisiune microfon |
| 5 | Acceptă și vorbește | Vocea se aude din boxă; butonul pulsează, waveform-ul se mișcă, badge „ON AIR” cu cronometru, vibrație la pornire |
| 6 | Apasă din nou | Oprire cu fade, vibrație, „MICROPHONE OFF / TAP TO START” |
| 7 | CHANGE SPEAKER → selectează „iPhone” | Microfonul se oprește: „AUDIO MOVED TO IPHONE” |

## C. Sunet

- [ ] Fiecare preset (SPEECH, POWER VOICE, NATURAL, KARAOKE) schimbă audibil vocea în timp real.
- [ ] KARAOKE: reverb subtil; apare slider-ul REVERB.
- [ ] Fiecare slider (MIC GAIN, MASTER, BASS, MID, TREBLE, VOICE CLARITY) are efect audibil imediat.
- [ ] Mutarea unui slider după un preset → eticheta „EDITED”.
- [ ] RESET AUDIO → valori implicite (SPEECH, gain 0 dB, master 80%).
- [ ] Strigă aproape de microfon cu MIC GAIN +18 dB → fără distorsiune dură (limiter), apare „PEAK”.
- [ ] Setările rămân după repornirea aplicației.

## D. Siguranță

- [ ] **Feedback**: apropie iPhone-ul de boxă cu MASTER mare. Așteptat: banner „FEEDBACK SUPPRESSED · Howl at X kHz”, șuieratul dispare în < 1 s; contorul *FEEDBACK EVENTS* crește.
- [ ] **Deconectare**: oprește boxa în timpul transmisiei → oprire imediată, vibrație de eroare, „SPEAKER DISCONNECTED”. Sunetul NU trece pe difuzorul iPhone.
- [ ] **Apel**: sună-te de pe alt telefon → „INTERRUPTED”; după apel, **RESUME** repornește.
- [ ] **Siri / alarmă**: la fel ca apelul.
- [ ] **Ecran blocat**: blochează telefonul în LIVE → vocea continuă (indicator portocaliu iOS).
- [ ] **Music mix** (Play With Music Apps = ON): pornește Spotify, apoi microfonul → muzica și vocea se aud împreună.
- [ ] **Permisiune refuzată**: *Settings → Air Mic → Microphone = off* → la apăsare apare alerta cu „Open Settings”.

## E. Măsurarea latenței

1. Cameră liniștită, boxa la 0,5–1 m, volum ≥ 50%.
2. *SETTINGS → LATENCY → MEASURE LATENCY* (funcționează și cu microfonul oprit).
3. Se aud 4 beep-uri scurte; rezultatul apare la *MEASURED*.
4. Repetă de 3 ori și notează valorile:

| Boxă | Low Latency | Măsurat #1 | #2 | #3 | iOS reported |
|---|---|---|---|---|---|
| JBL ______ | ON | | | | |
| JBL ______ | OFF | | | | |

Valori normale: 150–300 ms. Dacă testul spune „Test tone not detected”, crește volumul boxei.

## F. Stabilitate — minimum 15 minute

1. Încarcă iPhone-ul ≥ 50%, *Keep Screen Awake* = ON.
2. Pornește microfonul și lasă-l LIVE ≥ 15 minute, vorbind periodic (sau cu radio/TV pornit în cameră la volum mic).
3. În minutele 5–10 blochează ecranul 1 minut, apoi deblochează.
4. La final verifică *SETTINGS → SESSION DIAGNOSTICS*:

| Câmp | Așteptat |
|---|---|
| LIVE FOR | ≥ 15:00, crește continuu |
| ENGINE RESTARTS | 0 (sau mic, dacă iOS a schimbat formatul) |
| INTERRUPTIONS | 0 dacă nu au fost apeluri |
| Audio | fără întreruperi, pocnituri sau drift de întârziere audibil |

5. Opțional: Xcode → *Debug Navigator* pentru CPU (< 15% tipic) și memorie (stabilă, fără creștere).

## G. Compatibilitate

Testează pe cel puțin două boxe dacă e posibil (de ex. JBL Flip + JBL Charge/Go) și un iPhone mai vechi. Dacă apar pocnituri pe un iPhone mai vechi, dezactivează *Low Latency Mode*.
