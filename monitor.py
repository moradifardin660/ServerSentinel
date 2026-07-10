#!/usr/bin/env python3
# ServerSentinel v2.0 - monitor.py
import os, sys, time, signal, argparse, logging
from datetime import datetime
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from core.collector import MetricsCollector
from core.dashboard import Dashboard
from core.logger import MetricsLogger
from alerts.manager import AlertManager
from config.settings import Settings
from utils.helpers import setup_logging, print_banner

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--interval', type=int, default=2)
    parser.add_argument('--daemon', action='store_true')
    parser.add_argument('--config', default='config/settings.ini')
    parser.add_argument('--log-dir', default='logs')
    parser.add_argument('--alert-test', action='store_true')
    parser.add_argument('--report', action='store_true')
    parser.add_argument('--no-color', action='store_true')
    parser.add_argument('--debug', action='store_true')
    args = parser.parse_args()
    signal.signal(signal.SIGINT, lambda s,f: sys.exit(0))
    logger = setup_logging(args.log_dir, logging.DEBUG if args.debug else logging.INFO)
    if not args.daemon: print_banner()
    settings = Settings(args.config)
    collector = MetricsCollector(settings)
    alert_manager = AlertManager(settings, logger)
    metrics_logger = MetricsLogger(args.log_dir, logger)
    if args.alert_test:
        alert_manager.send_test_alert(); sys.exit(0)
    if args.report:
        import json
        metrics = collector.collect_all()
        metrics_logger.log_snapshot(metrics)
        sys.exit(0)
    if args.daemon:
        while True:
            try:
                metrics = collector.collect_all()
                for alert in alert_manager.check_thresholds(metrics):
                    alert_manager.send_alert(alert, metrics)
                metrics_logger.log_metrics(metrics)
                time.sleep(args.interval)
            except Exception as e:
                logger.error(str(e)); time.sleep(args.interval)
    else:
        Dashboard(collector, alert_manager, metrics_logger, settings, args).run()

if __name__ == '__main__':
    main()
