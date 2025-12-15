# mac-clean

Repository minimale con due script shell per macOS che facilitano operazioni di manutenzione e avvio di utilità da riga di comando.

## Contenuto

- [system-cleanup.sh](system-cleanup.sh) — Script per operazioni di pulizia del sistema.
- [system-console-app.sh](system-console-app.sh) — Script per avviare/gestire una semplice applicazione console o utilità.

## Panoramica dei file

**[system-cleanup.sh](system-cleanup.sh)**
- Scopo: fornire un insieme di azioni di pulizia per liberare spazio e rimuovere file temporanei comuni su macOS.
- Cosa fa (aspettative generali): svuotamento di cache utente/sistema, svuotamento del Cestino, rimozione di file temporanei e di log non necessari. Il comportamento esatto dipende dal contenuto dello script — si raccomanda di ispezionarlo prima dell'esecuzione.
- Permessi: spesso richiede permessi elevati per pulire cartelle di sistema; potrebbe essere necessario eseguirlo con `sudo`.
- Esempio di esecuzione:

```bash
chmod +x system-cleanup.sh
sudo ./system-cleanup.sh
```

- Avvertenze: eseguire solo dopo aver letto il contenuto dello script; fare backup di dati importanti; evitare esecuzioni automatiche su macchine di produzione senza test.

**[system-console-app.sh](system-console-app.sh)**
- Scopo: avviare o configurare una semplice applicazione console o un tool di utilità attraverso uno script shell.
- Cosa fa (aspettative generali): può impostare variabili d'ambiente, predisporre percorsi, log e lanciare un binario o uno script interpretato (ad esempio Node.js, Python, o un'applicazione compilata). Il comportamento preciso dipende dal contenuto del file.
- Permessi: di norma non richiede privilegi elevati, a meno che non avvii servizi o operazioni di sistema.
- Esempio di esecuzione:

```bash
chmod +x system-console-app.sh
./system-console-app.sh
```


## Requisiti
- macOS (versione compatibile con gli strumenti usati negli script)
- Shell compatibile (bash, zsh — verificare la prima riga `#!` degli script)
- Permessi di esecuzione sui file: `chmod +x <file>`

## Linee guida rapide
- Leggere sempre gli script prima di eseguirli: `less system-cleanup.sh`.
- Eseguire in modalità di test/dry-run se lo script lo supporta.
- Eseguire backup regolari dei dati importanti.

## Come modificare
- Aprire gli script con l'editor preferito (es. `nano`, `vim`, VS Code) e adattare le azioni necessarie.
- Dopo modifiche, testare su una macchina non critica.

## Contribuire
- Aprire issue o inviare patch se vuoi migliorare la documentazione o gli script. In mancanza di un workflow Git formale, invia i cambiamenti come file aggiornati.

## Contatti
- Autore: mantenitore locale del progetto (modificare questo README con i contatti desiderati).

---
Nota: questo README fornisce una descrizione generale basata sui nomi dei file presenti. Per dettagli operativi esatti, apri e leggi il contenuto di ciascuno script prima dell'esecuzione.
