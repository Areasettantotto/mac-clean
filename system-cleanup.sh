#!/bin/zsh
# ============================================================
# System Maintenance Script - Adobe + Docker + Spotlight Optimizer
# Autore: Marco Busato + ChatGPT
# Descrizione:
#  - Chiude i processi Adobe in background
#  - Pulisce cache Adobe, InDesign, Photoshop, Illustrator
#  - Disattiva LaunchAgents/Daemons non essenziali
#  - Pulisce cache e build inutili di Docker senza toccare i container attivi
#  - Controlla e monitora lo stato dell’indicizzazione Spotlight
#  - Mostra spazio disco recuperato e crea un log
#  - Supporta parametro "--quick" per saltare il controllo Spotlight
#
# Modalità d'uso:
#  - ./system_cleanup.sh
#  - ./system_cleanup.sh --quick
# ============================================================

echo "🧹 Pulizia sistema in corso... (richiede password admin)"
sudo -v

START_SPACE=$(df -h / | tail -1 | awk '{print $4}')
LOG_FILE="$HOME/Desktop/System_Clean_Log_$(date +%Y%m%d_%H%M%S).txt"

# ============================================================
# ⚙️  OPZIONE QUICK MODE
# ============================================================
QUICK_MODE=false
if [[ "$1" == "--quick" ]]; then
    QUICK_MODE=true
    echo "⚡ Modalità rapida attivata: salto il controllo Spotlight."
fi

# ============================================================
# 🔍 0️⃣ MONITORAGGIO INDICIZZAZIONE SPOTLIGHT
# ============================================================
if [ "$QUICK_MODE" = false ]; then
    echo "\n🔍 Verifica stato indicizzazione Spotlight..."
    SPOTLIGHT_STATUS=$(mdutil -s / | grep -i "Indexing enabled")

    if [[ "$SPOTLIGHT_STATUS" == *"Indexing enabled."* ]]; then
        echo "  → Spotlight attivo. Controllo avanzamento..."
        mdfind -status | tee -a "$LOG_FILE"

        read "wait_for_index?Vuoi attendere che l’indicizzazione finisca prima di procedere? [s/N]: "
        if [[ "$wait_for_index" =~ ^[sS]$ ]]; then
            echo "\n⏳ Attendo completamento indicizzazione (potrebbe richiedere tempo)..."
            while mdfind -status | grep -q "Scanning"; do
                STATUS=$(mdfind -status | grep -E "Indexed|Scanning|Items")
                echo "  → $STATUS"
                sleep 20
            done
            echo "✅ Indicizzazione Spotlight completata."
        else
            echo "⚙️  Procedo con la pulizia senza attendere la fine."
        fi
    else
        echo "ℹ️  Spotlight non attivo o indicizzazione già completata."
    fi
fi

# ============================================================
# 🔸 1️⃣ CHIUSURA PROCESSI ADOBE
# ============================================================
echo "\n🔸 Arresto processi Adobe..."
for proc in "Creative Cloud" "Adobe Desktop Service" "AdobeIPCBroker" "CCLibrary" "CCXProcess" "Core Sync"; do
    killall "$proc" 2>/dev/null && echo "  → $proc chiuso" || echo "  → $proc non attivo"
done

# ============================================================
# 🔸 2️⃣ BACKUP E DISATTIVAZIONE AGENTI ADOBE
# ============================================================
BACKUP_DIR="$HOME/Desktop/Adobe_Agents_Backup_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

echo "🔸 Disattivazione avvio automatico Adobe..."
mv ~/Library/LaunchAgents/com.adobe.* "$BACKUP_DIR" 2>/dev/null
sudo mv /Library/LaunchAgents/com.adobe.* "$BACKUP_DIR" 2>/dev/null
sudo mv /Library/LaunchDaemons/com.adobe.* "$BACKUP_DIR" 2>/dev/null
echo "  → File di avvio spostati in: $BACKUP_DIR"

# ============================================================
# 🔸 3️⃣ PULIZIA CACHE ADOBE
# ============================================================
echo "🔸 Pulizia cache Adobe..."
rm -rf ~/Library/Caches/Adobe/* 2>/dev/null
rm -rf ~/Library/Application\ Support/Adobe/Common/Media\ Cache* 2>/dev/null
rm -rf ~/Library/Application\ Support/Adobe/CEP/extensions/* 2>/dev/null
rm -rf ~/Library/Preferences/Adobe\ InDesign/Version*/Caches 2>/dev/null
rm -rf ~/Library/Preferences/Adobe\ Photoshop*/Temp 2>/dev/null
rm -rf ~/Library/Preferences/Adobe\ Illustrator*/en_US*/x64/Caches 2>/dev/null
echo "  → Cache Adobe eliminata"

# ============================================================
# 🔸 4️⃣ PULIZIA CACHE DOCKER
# ============================================================
echo "\n🐳 Pulizia cache Docker..."
docker builder prune -f >/dev/null && echo "  → Cache build Docker rimossa"
docker image prune -f >/dev/null && echo "  → Immagini inutilizzate rimosse"
docker volume prune -f >/dev/null && echo "  → Volumi orfani rimossi"

if [ -f "$HOME/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw" ]; then
    DOCKER_SIZE=$(du -sh "$HOME/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw" | awk '{print $1}')
    echo "  → File Docker.raw attuale: $DOCKER_SIZE"
fi

# ============================================================
# 🔸 5️⃣ PULIZIA CACHE DI SISTEMA MINIMALE
# ============================================================
echo "\n🔸 Pulizia cache di sistema utente..."
rm -rf ~/Library/Caches/* 2>/dev/null
echo "  → Cache utente svuotata"

# ============================================================
# 🔸 6️⃣ REPORT FINALE
# ============================================================
END_SPACE=$(df -h / | tail -1 | awk '{print $4}')
START_NUM=$(df -k / | tail -1 | awk '{print $4}')
END_NUM=$(df -k / | tail -1 | awk '{print $4}')
FREED_SPACE=$((END_NUM - START_NUM))

echo "\n💾 Spazio libero prima: $START_SPACE"
echo "💾 Spazio libero dopo:  $END_SPACE"
echo "\n📄 Log salvato in: $LOG_FILE"

{
    echo "🕓 $(date)"
    echo "Spazio libero prima: $START_SPACE"
    echo "Spazio libero dopo:  $END_SPACE"
    echo "Backup agenti Adobe: $BACKUP_DIR"
    echo "Eseguito in modalità: $([[ $QUICK_MODE == true ]] && echo 'QUICK' || echo 'NORMALE')"
    echo "Log generato da: $(whoami)"
} >> "$LOG_FILE"

if command -v osascript &>/dev/null; then
    osascript -e 'display notification "Pulizia completata e sistema ottimizzato" with title "✅ Manutenzione macOS"'
fi

echo "\n✅ Pulizia completata! Riavvia il Mac per applicare pienamente le modifiche."
