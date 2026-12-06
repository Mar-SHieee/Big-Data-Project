#!/usr/bin/env bash
set -euo pipefail

ROLE="${1:-client}"

case "$ROLE" in
  namenode)
    if [ ! -d "/hadoop/dfs/name/current" ]; then
      echo "Formatting HDFS NameNode..."
      hdfs namenode -format -force -nonInteractive
    fi
    exec hdfs namenode
    ;;
  datanode)
    exec hdfs datanode
    ;;
  resourcemanager)
    exec yarn resourcemanager
    ;;
  nodemanager)
    exec yarn nodemanager
    ;;
  spark-master)
    export SPARK_NO_DAEMONIZE=true
    exec "${SPARK_HOME}/sbin/start-master.sh"
    ;;
  spark-worker)
    export SPARK_NO_DAEMONIZE=true
    exec "${SPARK_HOME}/sbin/start-worker.sh" "spark://spark-master:7077"
    ;;
  spark-history)
    export SPARK_NO_DAEMONIZE=true
    exec "${SPARK_HOME}/sbin/start-history-server.sh"
    ;;
  client)
    echo "Client container ready. Use 'docker compose exec client bash' to run jobs."
    exec tail -f /dev/null
    ;;
  *)
    echo "Unknown role: $ROLE"
    exit 1
    ;;
esac
