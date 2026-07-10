# ⚡ ServerSentinel — Professional Server Monitor v2.0

## 🚀 Quick Start
```bash
pip3 install psutil
chmod +x sentinel.sh monitor.py
./sentinel.sh start        # TUI dashboard
./sentinel.sh report       # Quick bash report
```

## 📦 Features
- CPU: usage, per-core, frequency, IOWait, history graph
- Memory: RAM + Swap with full breakdown
- Disk: all partitions + I/O rates
- Network: per-interface TX/RX rates, errors, drops
- Processes: Top 10 by CPU & Memory, zombie detection
- Services: systemd health checks
- Logs: system log errors (journald + syslog)
- Temperatures: CPU/sensor monitoring
- Alerts: Email (SMTP) + Telegram Bot
- TUI: 8-tab curses dashboard with live graphs
- Daemon: background mode with PID management
- Logging: CSV + JSON with gzip rotation

## 🖥️ Dashboard Tabs
[Overview] [CPU] [Memory] [Disk] [Network] [Processes] [Services] [Logs]

Keyboard: ← → Switch tabs | 1-8 Jump | r Refresh | a Clear alerts | q Quit

## 📁 Structure
```
server-monitor/
├── monitor.py          # Main entry point
├── sentinel.sh         # Bash companion
├── config/settings.ini # Configuration
├── core/collector.py   # Metrics engine
├── core/dashboard.py   # Curses TUI
├── core/logger.py      # CSV/JSON logging
├── alerts/manager.py   # Email + Telegram alerts
└── logs/               # Auto-created log files
```

## ⚙️ Configuration (config/settings.ini)
```ini
[thresholds]
cpu_percent = 90
memory_percent = 90
disk_percent = 85

[alerts]
telegram_enabled = true
email_enabled = false

[telegram]
bot_token = YOUR_TOKEN
chat_id = YOUR_CHAT_ID
```

## 🔧 Commands
```bash
./sentinel.sh install          # Install psutil
./sentinel.sh start            # TUI dashboard
./sentinel.sh daemon           # Background daemon
./sentinel.sh stop             # Stop daemon
./sentinel.sh report           # Quick status
./sentinel.sh top-cpu          # Top CPU processes
./sentinel.sh check-disk       # Disk check
./sentinel.sh setup-cron 5     # Cron every 5min
./sentinel.sh install-service  # Systemd service
./sentinel.sh logs             # Tail logs
```

## ✅ Requirements
- Python 3.6+
- psutil (pip3 install psutil)
- bash 4.0+
- Linux / WSL / macOS
