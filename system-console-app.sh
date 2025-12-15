#!/bin/zsh
# System Maintenance Console App - Advanced
# Autore: Marco Busato + ChatGPT
# Rendilo eseguibile: chmod +x ~/Desktop/system-console-app.sh
# Uso: ~/Desktop/system-console-app.sh [--quick] [--dry-run]

set -euo pipefail


# zsh: evita errori quando un glob non matcha nulla
setopt null_glob
# -------------------------
DRY_RUN=false
QUICK_MODE=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    --quick) QUICK_MODE=true ;;
  esac
done

run_cmd() {
  if [ "$DRY_RUN" = true ]; then
    echo "[DRY-RUN] $*"
  else
    "$@"
  fi
}

# Basic env
USER_HOME="$HOME"
LOG_DIR="$HOME/Desktop/system_maintenance_logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/System_Maintenance_$(date +%Y%m%d_%H%M%S).log"
HTML_REPORT="$LOG_DIR/disk_report_$(date +%Y%m%d_%H%M%S).html"

# Utility: confirmation
confirm() {
  # $1 = prompt, returns 0 if yes
  read "ans?${1} [s/N]: "
  if [[ "$ans" =~ ^[sSyY]$ ]]; then
    return 0
  else
    return 1
  fi
}

# Pretty header
echo "=========================================="
echo " System Maintenance Console - Advanced"
echo "=========================================="
echo "Log: $LOG_FILE"
echo "" | tee -a "$LOG_FILE"

# Function: disk scan top N
disk_scan() {
  N=${1:-15}
  echo "🔍 Scansione spazio disco (TOP $N cartelle nella tua Home)..."
  echo "--- TOP $N in $USER_HOME ---" | tee -a "$LOG_FILE"
  { du -sh "$USER_HOME"/* 2>/dev/null || true } | sort -h | tail -n "$N" | tee -a "$LOG_FILE"
  # Also check Library specifically
  echo "" | tee -a "$LOG_FILE"
  echo "--- TOP $N in $HOME/Library ---" | tee -a "$LOG_FILE"
  { du -sh "$USER_HOME/Library"/* 2>/dev/null || true } | sort -h | tail -n "$N" | tee -a "$LOG_FILE"
}

# Function: disk scan full (dangerous if run on /)
disk_scan_privatevar() {
  echo "🔍 Analisi /private/var (richiede sudo)..."
  if [ "$DRY_RUN" = true ]; then
    echo "[DRY-RUN] sudo du -sh /private/var/* | sort -h | tail -n 20"
  else
    { sudo du -sh /private/var/* 2>/dev/null || true } | sort -h | tail -n 20 | tee -a "$LOG_FILE"
  fi
}

# Function: clean caches (safe list)
clean_caches() {
  echo "🧹 Pulizia cache principali..."
  local arr=(
    "$USER_HOME/Library/Caches/*"
    "$USER_HOME/Library/Caches/com.microsoft.VSCode/*"
    "$USER_HOME/Library/Caches/com.microsoft.VSCodeInsiders/*"
    "$USER_HOME/Library/Application Support/Code/Cache/*"
    "$USER_HOME/Library/Application Support/Code/CachedData/*"
    "$USER_HOME/Library/Application Support/Code/Crashpad/*"
    "$USER_HOME/Library/Caches/Google/Chrome/*"
    "$USER_HOME/Library/Application Support/Google/Chrome/Default/Cache/*"
    "$USER_HOME/Library/Application Support/BraveSoftware/Brave-Browser/Default/Cache/*"
  )
  for p in "${arr[@]}"; do
    echo "  → rm -rf $p"
    if confirm "  Confermi cancellazione di $p ?"; then
      if run_cmd rm -rf -- ${~p}; then echo "    OK"; else echo "    SKIPPED/ERR"; fi
    else
      echo "    Saltato."
    fi
  done
}

# Function: docker prune (safe)
clean_docker() {
  if command -v docker >/dev/null 2>&1; then
    echo "🐳 Docker: rimuovo cache e risorse inutilizzate (builder, images, volumes)"
    if confirm "Eseguire docker builder/image/volume prune? (richiede che docker sia acceso)"; then
      run_cmd docker builder prune -f || true
      run_cmd docker image prune -f || true
      run_cmd docker volume prune -f || true
    else
      echo "  Saltato Docker prune."
    fi
  else
    echo "  Docker non trovato, skip."
  fi
}

# Function: remove system logs (safe)
clean_logs() {
  echo "🗂️ Pulizia log utente (/Library/Logs e ~/Library/Logs)"
  if confirm "Rimuovere i log utente in ~/Library/Logs ?"; then
    run_cmd rm -rf -- "$USER_HOME/Library/Logs/"* || true
  else
    echo "  Saltato ~/Library/Logs"
  fi
  if confirm "Rimuovere log di sistema meno recenti in /private/var/log ? (richiede sudo)"; then
    if [ "$DRY_RUN" = true ]; then
      echo "[DRY-RUN] sudo rm -rf -- /private/var/log/asl/*"
    else
      sudo rm -rf -- /private/var/log/asl/* 2>/dev/null || true
    fi
  else
    echo "  Saltato /private/var/log"
  fi
}

# Function: apfs snapshots thin/delete
clean_apfs_snapshots() {
  echo "💽 Controllo e rimozione snapshot APFS locali (via tmutil)"
  if confirm "Vuoi cercare e rimuovere snapshot locali (tmutil)?"; then
    if [ "$DRY_RUN" = true ]; then
      echo "[DRY-RUN] tmutil listlocalsnapshots /"
    else
      SNAP_COUNT=$(tmutil listlocalsnapshots / 2>/dev/null | grep -cE 'com\.apple\.TimeMachine\.' || true)
      if [ "$SNAP_COUNT" -gt 0 ]; then
        echo "  Trovati snapshot locali: $SNAP_COUNT"
        echo "  Eseguo thinlocalsnapshots..."
        if [ "$DRY_RUN" = true ]; then
          echo "[DRY-RUN] sudo tmutil thinlocalsnapshots / 9999999999 4"
        else
          sudo tmutil thinlocalsnapshots / 9999999999 4 || true
        fi
      else
        echo "  Nessuno snapshot locale trovato."
      fi
    fi
  else
    echo "  Saltato gestione snapshot APFS."
  fi
}

# Function: VSCode extension cleanup helper (show duplicates)
vscode_extensions_cleanup() {
  if [ -d "$HOME/.vscode/extensions" ]; then
    echo "🔎 Analisi estensioni VS Code (~/.vscode/extensions)..."
    ls -1 ~/.vscode/extensions | sort | uniq -c | sort -nr | tee -a "$LOG_FILE"
    if confirm "Rimuovere versioni duplicate (keep latest) dalle estensioni?"; then
      # Safe approach: list grouped and prompt per group
      for ext in $(ls -1 ~/.vscode/extensions | cut -d'-' -f1 | sort -u); do
        matches=($(ls -1 ~/.vscode/extensions | grep "^$ext" || true))
        if [ ${#matches[@]} -gt 1 ]; then
          echo "  $ext -> ${matches[*]}"
          if confirm "  Rimuovere versioni più vecchie di $ext (keep latest)?"; then
            # keep last (sorted)
            keep=$(printf "%s\n" "${matches[@]}" | sort | tail -n 1)
            for m in "${matches[@]}"; do
              if [[ "$m" != "$keep" ]]; then
                run_cmd rm -rf -- "$HOME/.vscode/extensions/$m" || true
                echo "    Rimosso $m"
              fi
            done
          fi
        fi
      done
    fi
  else
    echo "  Nessuna cartella ~/.vscode/extensions trovata."
  fi
}

# Function: safe uninstall app (find associated files)
safe_uninstall_app() {
  echo "🧰 Disinstallazione sicura di un'app (trova file associati)"
  read "appname?Inserisci il nome dell'app (es. 'Slack.app' o 'Xcode.app'): "
  APP_PATHS=()
  if [ -d "/Applications/$appname" ]; then APP_PATHS+=("/Applications/$appname"); fi
  if [ -d "$HOME/Applications/$appname" ]; then APP_PATHS+=("$HOME/Applications/$appname"); fi
  if [ ${#APP_PATHS[@]} -eq 0 ]; then
    # try mdfind
    echo "  Non trovata in /Applications, cerco con mdfind (potrebbe richiedere tempo)..."
    if command -v mdfind >/dev/null 2>&1; then
      found=$(mdfind "kMDItemFSName == '$appname'wc" 2>/dev/null || true)
      echo "  Risultati ricerca: $found"
    fi
    echo "  Procedo con ricerca manuale di file associati..."
  fi
  # Search common locations
  echo "  Cerco file associati in ~/Library e /Library..."
  if [ "$DRY_RUN" = true ]; then
    echo "[DRY-RUN] echo '--- File in ~/Library relativi a $appname ---' >> $LOG_FILE"
    echo "[DRY-RUN] find \"$HOME/Library\" -iname \"*${appname%.*}*\" 2>/dev/null | tee -a $LOG_FILE | head -n 200"
    echo "[DRY-RUN] echo '--- File in /Library relativi a $appname ---' >> $LOG_FILE"
    echo "[DRY-RUN] sudo find /Library -iname \"*${appname%.*}*\" 2>/dev/null | tee -a $LOG_FILE | head -n 200"
  else
    echo "--- File in ~/Library relativi a $appname ---" >> "$LOG_FILE"
    find "$HOME/Library" -iname "*${appname%.*}*" 2>/dev/null | tee -a "$LOG_FILE" | head -n 200 || true
    echo "--- File in /Library relativi a $appname ---" >> "$LOG_FILE"
    sudo find /Library -iname "*${appname%.*}*" 2>/dev/null | tee -a "$LOG_FILE" | head -n 200 || true
  fi
  if confirm "Vuoi cancellare i file listati nel log (solo se sai cosa sono)?"; then
    # Danger: user confirmed - ask final confirmation
    echo "  ATTENZIONE: questa operazione eliminerà i file indicati nel log."
    if confirm "Confermi definitivamente?"; then
      # We will parse the log for lines containing the appname and remove them (careful)
      # Safer approach: ask user to edit the log and supply path list - keep simple: run interactive delete
      echo "  Apertura di una lista interattiva per cancellazione..."
      tmpfile=$(mktemp)
      grep -i "${appname%.*}" "$LOG_FILE" | sed 's/^[ \t]*//' | grep '^/' > "$tmpfile"
      if [ -s "$tmpfile" ]; then
        echo "  Lista file salvata in $tmpfile. Procedo a cancellare riga per riga..."
        while read -r f; do
          echo "    -> $f"
          if confirm "      Cancella questo file/dir?"; then
            if [[ -n "$f" && "$f" == /* ]]; then
              run_cmd sudo rm -rf -- "$f" || true
            else
              echo "      (riga non valida, skip)"
            fi
          else
            echo "      Saltato."
          fi
        done < "$tmpfile"
        rm -f "$tmpfile"
      else
        echo "  Nessun file trovato o il log non contiene voci."
      fi
    else
      echo "  Operazione cancellata."
    fi
  else
    echo "  Saltata cancellazione."
  fi
}

# Function: RAM optimization (best-effort)
optimize_ram() {
  echo "⚡ Ottimizzazione RAM (best-effort)..."
  echo "Nota: macOS gestisce la memoria; questi comandi fanno una pulizia limitata."
  if confirm "Eseguire tentativo di liberare memoria (sudo purge / memory_pressure)?"; then
    if command -v purge >/dev/null 2>&1; then
      run_cmd sudo purge || true
      echo "  purge eseguito."
    else
      echo "  purge non disponibile. Uso memory_pressure se presente."
      if command -v memory_pressure >/dev/null 2>&1; then
        run_cmd memory_pressure -s || true
        echo "  memory_pressure eseguito."
      else
        echo "  Nessun comando utile trovato. Consiglio di riavviare il Mac per liberare RAM pienamente."
      fi
    fi
  else
    echo "  Saltato ottimizzazione RAM."
  fi
}

# Function: generate HTML report simple
generate_html_report() {
  echo "📊 Generazione report HTML semplice..."
  # collect top directories
  TOP_HOME=$({ du -sh "$USER_HOME"/* 2>/dev/null || true } | sort -h | tail -n 20)
  TOP_LIB=$({ du -sh "$USER_HOME/Library"/* 2>/dev/null || true } | sort -h | tail -n 20)
  cat > "$HTML_REPORT" <<EOF
<!doctype html>
<html>
<head><meta charset="utf-8"><title>Disk Report</title>
<style>
body{font-family: -apple-system, system-ui, sans-serif; padding: 20px;}
.bar{background:#e6e6e6;border-radius:6px;padding:8px;margin:6px 0;}
.span{display:inline-block;height:18px;border-radius:6px;background:#4a90e2;}
pre{background:#f7f7f7;padding:10px;border-radius:6px;overflow:auto;}
</style>
</head>
<body>
<h1>Disk Report - $(date)</h1>
<h2>Top entries in Home</h2>
<pre>$TOP_HOME</pre>
<h2>Top entries in ~/Library</h2>
<pre>$TOP_LIB</pre>
<p>Report generato da System Maintenance Console.</p>
</body>
</html>
EOF
  echo "  Report salvato in: $HTML_REPORT"
  if [ "$DRY_RUN" = false ]; then
    run_cmd open "$HTML_REPORT" || true
  fi
}

# Function: create launchd plist for weekly schedule
create_launchagent() {
  PLIST="$HOME/Library/LaunchAgents/com.user.systemmaintenance.plist"
  echo "⚙️ Creazione LaunchAgent per schedule (weekly)"
  if confirm "Creare/abilitare LaunchAgent per eseguire lo script una volta alla settimana?"; then
    cat > /tmp/com.user.systemmaintenance.plist <<EOP
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.user.systemmaintenance</string>
  <key>ProgramArguments</key>
  <array>
    <string>$HOME/system-console-app.sh</string>
    <string>--quick</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Weekday</key><integer>1</integer>
    <key>Hour</key><integer>3</integer>
    <key>Minute</key><integer>0</integer>
  </dict>
  <key>StandardOutPath</key><string>$LOG_DIR/launchagent_out.log</string>
  <key>StandardErrorPath</key><string>$LOG_DIR/launchagent_err.log</string>
</dict>
</plist>
EOP
    run_cmd mkdir -p "$HOME/Library/LaunchAgents"
    run_cmd mv /tmp/com.user.systemmaintenance.plist "$PLIST"
    run_cmd launchctl load -w "$PLIST" || true
    echo "  LaunchAgent creato in: $PLIST"
  else
    echo "  Saltato creazione LaunchAgent."
  fi
}

# Interactive menu
main_menu() {
  while true; do
    echo ""
    echo "====================== MENU ======================"
    echo "1) Scanner spazio disco (Home + Library)"
    echo "2) Pulizie rapide (caches: VSCode, Chrome, system)"
    echo "3) Docker prune"
    echo "4) Pulizia logs (user + system)"
    echo "5) Gestione snapshot APFS"
    echo "6) Analisi /private/var (sudo)"
    echo "7) Analisi e pulizia estensioni VSCode"
    echo "8) Disinstallazione sicura app"
    echo "9) Ottimizzazione RAM (best-effort)"
    echo "10) Genera report HTML e apri"
    echo "11) Crea LaunchAgent (schedulazione settimanale)"
    echo "12) Esegui tutte le pulizie consigliate (chiederà conferme)"
    echo "0) Esci"
    echo "--------------------------------------------------"
    read "choice?Scegli un'opzione: "
    case "$choice" in
      1) disk_scan 20 ;;
      2) clean_caches ;;
      3) clean_docker ;;
      4) clean_logs ;;
      5) clean_apfs_snapshots ;;
      6) disk_scan_privatevar ;;
      7) vscode_extensions_cleanup ;;
      8) safe_uninstall_app ;;
      9) optimize_ram ;;
      10) generate_html_report ;;
      11) create_launchagent ;;
      12)
         echo "Esecuzione pipeline consigliata..."
         disk_scan 15
         clean_caches
         clean_docker
         clean_logs
         clean_apfs_snapshots
         generate_html_report
         ;;
      0) echo "Uscita. Log salvato in $LOG_FILE"; break ;;
      *) echo "Scelta non valida." ;;
    esac
  done
}

# If quick mode, run a small default set
if [ "$QUICK_MODE" = true ]; then
  echo "Modalità QUICK: eseguo scansione e pulizie rapide (senza prompt estesi)."
  disk_scan 10
  # do caches but skip confirmations in quick mode
  DRY_RUN_BAK=$DRY_RUN
  DRY_RUN=false
  # Run non-interactively but still safe: ask implicit yes for common caches
  run_cmd rm -rf -- "$USER_HOME/Library/Caches/"* || true
  run_cmd rm -rf -- "$USER_HOME/Library/Caches/com.microsoft.VSCode/"* || true
  run_cmd rm -rf -- "$USER_HOME/Library/Application Support/Code/Cache/"* || true
  run_cmd rm -rf -- "$USER_HOME/Library/Application Support/Google/Chrome/Default/Cache/"* || true
  run_cmd docker builder prune -f || true
  DRY_RUN=$DRY_RUN_BAK
  generate_html_report
  echo "Quick run completato."
  exit 0
fi

# Start interactive console
main_menu

# Final log stamp
echo "Eseguito: $(date)" >> "$LOG_FILE"
echo "Fine sessione. Log: $LOG_FILE"
