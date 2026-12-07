# AIR MIC — Wireless Microphone

Aplicație iOS nativă (Swift + SwiftUI + AVAudioEngine) care transformă iPhone-ul într-un microfon wireless pentru boxe Bluetooth, inclusiv boxele JBL.

```
Microfonul iPhone → procesare audio → ieșire Bluetooth (A2DP) → boxa JBL
```

> Aplicație independentă. Nu are legătură cu HARMAN/JBL, nu folosește logo-ul sau fonturile JBL și spune asta în ecranul SETTINGS → ABOUT. Vezi „Nume și mărci comerciale” mai jos.

---

## 1. Cerințe

| | |
|---|---|
| Mac | macOS cu **Xcode 16 sau mai nou** (testat ca proiect pentru Xcode 16/26) |
| iPhone | iOS **17.0+**, dispozitiv fizic (simulatorul nu are Bluetooth) |
| Boxă | orice boxă Bluetooth (JBL Flip, Charge, Xtreme, Go, Clip, PartyBox…) |
| Cont | Apple ID gratuit este suficient pentru instalare pe propriul iPhone |

## 2. Compilare și instalare

1. Deschide `AirMic.xcodeproj` în Xcode.
2. Selectează targetul **AirMic** → *Signing & Capabilities* → alege **Team** (Apple ID-ul tău).
   Dacă Xcode spune că bundle ID-ul e ocupat, schimbă `com.example.airmic` cu ceva unic, de ex. `com.numele-tau.airmic`.
3. Conectează iPhone-ul prin cablu, selectează-l ca destinație și apasă **Run (⌘R)**.
4. La prima rulare pe iPhone: *Settings → General → VPN & Device Management* → aprobă certificatul de dezvoltator.
5. La prima apăsare pe butonul de microfon, iOS cere permisiunea pentru microfon.

Alternativ, proiectul poate fi regenerat:
- `python3 tools/generate_xcodeproj.py` (fără dependențe), sau
- `xcodegen` folosind `project.yml`.

Workflow-ul `.github/workflows/ios-build.yml` compilează automat proiectul pe un runner macOS (simulator + device, fără semnare) dacă urci codul pe GitHub.

## 3. Arhitectură

Motorul audio este complet separat de interfață:

```
AirMic/
├── App/
│   ├── AirMicApp.swift          punct de intrare
│   ├── AppModel.swift           mașina de stări (OFF / STARTING / LIVE / MEASURING),
│   │                            permisiuni, întreruperi, rutare, persistență setări
│   └── Haptics.swift
├── Audio/                       ← fără cod de UI
│   ├── AudioSessionController.swift  AVAudioSession, rută, notificări
│   ├── MicrophoneEngine.swift        graful AVAudioEngine, limiter, feedback guard,
│   │                                 măsurarea latenței
│   ├── SignalAnalyzer.swift          metering + detecție feedback (FFT, Accelerate)
│   └── AudioSettings.swift           parametri + preseturi
└── UI/
    ├── Theme.swift               culori, tipografie, carduri, butoane
    ├── RootView.swift            navigația de jos MIC / SOUND / SETTINGS, bannere
    ├── Mic/                      ecranul principal, butonul pulsant, waveform
    ├── Sound/                    preseturi + SOUND CONTROL
    ├── Settings/                 setări, latență, diagnostic, pagina de conexiune
    └── Components/               slider, AVRoutePickerView
```

### Lanțul audio (real, nu simulat)

```
inputNode (microfon iPhone, de jos, cardioid dacă hardware-ul permite)
 → AVAudioMixerNode            mono → stereo
 → AVAudioUnitEQ (0 benzi)     MIC GAIN  (−12…+18 dB)
 → AVAudioUnitEQ (8 benzi)     high-pass anti-zgomot · BASS · MID · TREBLE ·
                               VOICE CLARITY (prezență 3 kHz + tăiere „mud” 300 Hz) ·
                               2 filtre notch automate pentru feedback
 → DynamicsProcessor (AU Apple) compresor + expander blând (reduce zgomotul între fraze)
 → AVAudioUnitReverb           doar KARAOKE
 → PeakLimiter (AU Apple)      anti-clipping
 → AVAudioMixerNode            fade-in/out fără „pocnituri”, ducking la feedback
 → mainMixerNode               MASTER OUTPUT
 → outputNode → ruta iOS curentă (boxa Bluetooth A2DP)

AVAudioPlayerNode → mainMixerNode   doar pentru testul de latență (beep-uri)
```

Notă tehnică: AVFoundation nu are o clasă publică `AVAudioUnitDynamicsProcessor`. Compresorul și limiterul sunt Audio Unit-urile Apple `kAudioUnitSubType_DynamicsProcessor` și `kAudioUnitSubType_PeakLimiter`, încărcate prin `AVAudioUnitEffect` — echivalentul oficial.

Vocea nu trece prin `AVAudioPlayerNode` (asta ar adăuga buffering inutil): nodurile sunt conectate direct de la intrare la ieșire, ceea ce dă latența minimă posibilă. `AVAudioPlayerNode` este folosit pentru beep-urile de măsurare.

### Sesiunea audio

- Categoria `.playAndRecord` cu opțiunea **`.allowBluetoothA2DP`** (fără `.allowBluetooth`).
  Asta e esențial: cu HFP (`.allowBluetooth`), iOS ar lua microfonul din boxă și ar coborî calitatea la nivel de apel telefonic (8–16 kHz). Cu A2DP, intrarea rămâne microfonul iPhone, iar ieșirea e boxa, la calitate completă.
- Buffer I/O preferat 5 ms (modul Low Latency) sau 11,6 ms.
- `.mixWithOthers` opțional („Play With Music Apps”) — vocea se mixează peste Spotify / Apple Music, util la karaoke.
- `UIBackgroundModes = audio` — microfonul continuă cu ecranul blocat (iOS afișează indicatorul portocaliu).

## 4. Latența Bluetooth — ce e realist

Latența nu poate fi zero. Componentele ei:

| Etapă | Ordin de mărime |
|---|---|
| Microfon + convertor iPhone | ~2–5 ms |
| Buffere de procesare (2 × 5 ms) | ~10 ms |
| **Codec + buffer Bluetooth A2DP (SBC/AAC) în boxă** | **~120–250 ms** |
| Total tipic | **~150–300 ms** |

Partea Bluetooth e controlată de boxă și de iOS; nicio aplicație nu o poate elimina. Pentru public, vocea se aude clar; vorbitorul poate percepe un mic ecou propriu.

Aplicația arată două valori în **SETTINGS → LATENCY**:
- **iOS REPORTED** — `inputLatency + outputLatency + 2 × ioBufferDuration` raportate de `AVAudioSession`;
- **MEASURED** — măsurare acustică reală: 4 beep-uri trimise prin boxă sunt detectate de microfonul iPhone pe baza timestamp-urilor hardware (`AVAudioTime.hostTime`); se afișează mediana + un buffer de procesare.

## 5. Siguranță

| Cerință | Implementare |
|---|---|
| Clipping | PeakLimiter la final + compresor; indicator **PEAK** în UI |
| Feedback (microfonie) | detecție FFT a unui vârf stabil, cu ~28 dB peste restul spectrului, timp de 350 ms → notch îngust automat pe frecvența respectivă + reducere temporară a volumului; high-pass, expander și microfon cardioid reduc riscul |
| Difuzorul iPhone | aplicația **refuză** să pornească pe difuzorul/receptorul iPhone-ului (ar intra instant în microfonie) |
| Deconectarea boxei | `routeChange: oldDeviceUnavailable` → oprire imediată, haptic, banner |
| Întreruperi | apel / Siri / alarmă → oprire curată; după încheiere apare **RESUME**, microfonul nu se redeschide singur |
| Reset servicii media | toate obiectele audio sunt recreate |
| Schimbare format hardware | `AVAudioEngineConfigurationChange` → graful e refăcut și repornit automat |
| Permisiune | cerută explicit la prima pornire; dacă e refuzată, alertă cu link la Settings |
| Confidențialitate | **nicio înregistrare**: nu există cod care scrie audio pe disc, niciun cod de rețea |

## 6. Ce NU face aplicația (intenționat)

- Nu controlează funcții proprietare ale boxei (EQ JBL, lumini, PartyBoost/Auracast, baterie, firmware). Acestea folosesc un canal Bluetooth Low Energy separat, cu protocol privat, accesibil doar aplicației producătorului. Air Mic folosește exclusiv profilul audio standard A2DP, prin API-urile publice iOS.
- Nu folosește CoreBluetooth / BLE și nu cere permisiune Bluetooth: starea „Bluetooth audio” vine din ruta `AVAudioSession`.
- Nu poate deschide direct pagina Bluetooth din Settings (nu există API public); afișează instrucțiuni și selectorul audio iOS (`AVRoutePickerView`).
- iOS nu oferă lista tuturor boxelor disponibile — doar ruta activă. Alegerea se face în selectorul sistemului.

## 7. Testare

Vezi **[TESTING.md](TESTING.md)** — protocolul pentru iPhone fizic + boxă JBL, măsurarea latenței și testul de stabilitate de 15 minute.

## 8. Nume și mărci comerciale

„JBL” este marcă înregistrată HARMAN. Aplicația se numește **Air Mic** pe ecranul principal al telefonului, iar în interfață apare doar ca „compatibilă cu boxe Bluetooth, inclusiv JBL”, cu disclaimer. Paleta negru/charcoal/portocaliu și tipografia condensată bold sunt inspirate de ecosistem, fără logo-uri, fonturi sau elemente grafice JBL. Pentru publicare în App Store, evită „JBL” în numele aplicației (Apple respinge aplicațiile care folosesc mărci ale terților în nume fără autorizare).

## 9. Test off-device al procesării semnalului

`tools/dsp-harness/run.sh` compilează **nemodificate** `SignalAnalyzer.swift` și `AudioSettings.swift` pe Linux/macOS (cu un mic înlocuitor pentru Accelerate) și le testează cu semnale sintetice: zgomot, calibrarea VU-metrului, vorbire (fals pozitive), microfonie la 630 Hz / 2,5 kHz / 3,15 kHz, buffere mari de 4800 de cadre, notă cântată cu vibrato și preseturi.

```
docker run --rm -v "$PWD":/src -w /src swift:6.1-noble tools/dsp-harness/run.sh
```
