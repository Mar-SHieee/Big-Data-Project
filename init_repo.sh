#!/usr/bin/env bash
set -euo pipefail

# Run this script inside your project root directory (e.g., ~/bda-project)

# 1. Create directory structure
mkdir -p \
  docker/config \
  data/raw \
  data/processed \
  src/mapreduce \
  src/spark \
  src/utils \
  notebooks \
  logs \
  report

# Helper to create a file only if it doesn't already exist
write_if_missing() {
  local target="$1"
  if [ -e "$target" ]; then
    echo "Skipping existing file: $target"
  else
    cat > "$target"
    echo "Created: $target"
  fi
}

# 2. Root files
write_if_missing "requirements.txt" <<'EOF'
numpy==1.26.4
pandas==2.2.3
pyarrow==17.0.0
matplotlib==3.9.2
seaborn==0.13.2
scikit-learn==1.5.2
jupyter==1.1.1
EOF

write_if_missing ".gitignore" <<'EOF'
__pycache__/
*.py[cod]
.ipynb_checkpoints/
data/raw/*
!data/raw/.gitkeep
data/processed/*
!data/processed/.gitkeep
logs/*
!logs/.gitkeep
EOF

write_if_missing "README.md" <<'EOF'
# Big Data Analytics Final Project

Multi-node local Docker environment for Hadoop (HDFS, YARN, MapReduce Streaming) and Apache Spark (Standalone, PySpark).

## Quick Start
1. Place dataset files in `data/raw/`.
2. Start the cluster: `docker compose up -d --build`
3. Open a shell on the client node: `docker compose exec client bash`
EOF

write_if_missing "compose.yaml" <<'EOF'
name: bda-local-cluster

networks:
  bda-net:
    driver: bridge

volumes:
  namenode-data:
  datanode1-data:
  datanode2-data:

x-common-volumes: &common_volumes
  - ./data:/workspace/data
  - ./src:/workspace/src
  - ./notebooks:/workspace/notebooks
  - ./logs:/workspace/logs
  - ./docker/config/core-site.xml:/opt/hadoop/etc/hadoop/core-site.xml:ro
  - ./docker/config/hdfs-site.xml:/opt/hadoop/etc/hadoop/hdfs-site.xml:ro
  - ./docker/config/yarn-site.xml:/opt/hadoop/etc/hadoop/yarn-site.xml:ro
  - ./docker/config/mapred-site.xml:/opt/hadoop/etc/hadoop/mapred-site.xml:ro
  - ./docker/config/spark-defaults.conf:/opt/spark/conf/spark-defaults.conf:ro

services:
  namenode:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: namenode
    hostname: namenode
    command: ["namenode"]
    ports:
      - "9870:9870"
      - "8020:8020"
    volumes:
      - namenode-data:/hadoop/dfs/name
      - *common_volumes
    networks:
      - bda-net
    healthcheck:
      test: ["CMD-SHELL", "curl -sf http://localhost:9870/ > /dev/null || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 10

  datanode1:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: datanode1
    hostname: datanode1
    command: ["datanode"]
    depends_on:
      namenode:
        condition: service_healthy
    volumes:
      - datanode1-data:/hadoop/dfs/data
      - *common_volumes
    networks:
      - bda-net

  datanode2:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: datanode2
    hostname: datanode2
    command: ["datanode"]
    depends_on:
      namenode:
        condition: service_healthy
    volumes:
      - datanode2-data:/hadoop/dfs/data
      - *common_volumes
    networks:
      - bda-net

  resourcemanager:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: resourcemanager
    hostname: resourcemanager
    command: ["resourcemanager"]
    depends_on:
      namenode:
        condition: service_healthy
    ports:
      - "8088:8088"
    volumes:
      - *common_volumes
    networks:
      - bda-net

  nodemanager1:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: nodemanager1
    hostname: nodemanager1
    command: ["nodemanager"]
    depends_on:
      - resourcemanager
      - datanode1
    mem_limit: 2500m
    volumes:
      - *common_volumes
    networks:
      - bda-net

  nodemanager2:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: nodemanager2
    hostname: nodemanager2
    command: ["nodemanager"]
    depends_on:
      - resourcemanager
      - datanode2
    mem_limit: 2500m
    volumes:
      - *common_volumes
    networks:
      - bda-net

  spark-master:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: spark-master
    hostname: spark-master
    command: ["spark-master"]
    depends_on:
      namenode:
        condition: service_healthy
    environment:
      - SPARK_MASTER_HOST=spark-master
      - SPARK_MASTER_PORT=7077
      - SPARK_MASTER_WEBUI_PORT=8080
    ports:
      - "7077:7077"
      - "8080:8080"
    volumes:
      - *common_volumes
    networks:
      - bda-net

  spark-worker-1:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: spark-worker-1
    hostname: spark-worker-1
    command: ["spark-worker"]
    depends_on:
      - spark-master
    environment:
      - SPARK_WORKER_CORES=2
      - SPARK_WORKER_MEMORY=2g
    ports:
      - "8081:8081"
    mem_limit: 2500m
    volumes:
      - *common_volumes
    networks:
      - bda-net

  spark-worker-2:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: spark-worker-2
    hostname: spark-worker-2
    command: ["spark-worker"]
    depends_on:
      - spark-master
    environment:
      - SPARK_WORKER_CORES=2
      - SPARK_WORKER_MEMORY=2g
    ports:
      - "8082:8081"
    mem_limit: 2500m
    volumes:
      - *common_volumes
    networks:
      - bda-net

  client:
    build:
      context: .
      dockerfile: docker/Dockerfile
    container_name: client
    hostname: client
    command: ["client"]
    depends_on:
      - namenode
      - datanode1
      - datanode2
      - resourcemanager
      - spark-master
      - spark-worker-1
      - spark-worker-2
    environment:
      - SPARK_LOCAL_IP=client
    ports:
      - "8888:8888"
    volumes:
      - *common_volumes
    networks:
      - bda-net
EOF

# 3. Docker files
write_if_missing "docker/Dockerfile" <<'EOF'
FROM eclipse-temurin:17-jdk-jammy

ENV DEBIAN_FRONTEND=noninteractive
ENV HADOOP_VERSION=3.3.6
ENV SPARK_VERSION=3.5.3
ENV HADOOP_HOME=/opt/hadoop
ENV SPARK_HOME=/opt/spark
ENV HADOOP_CONF_DIR=${HADOOP_HOME}/etc/hadoop
ENV SPARK_CONF_DIR=${SPARK_HOME}/conf
ENV JAVA_HOME=/opt/java/openjdk
ENV PATH=${PATH}:${HADOOP_HOME}/bin:${HADOOP_HOME}/sbin:${SPARK_HOME}/bin:${SPARK_HOME}/sbin
ENV PYTHONPATH=${SPARK_HOME}/python:${SPARK_HOME}/python/lib/py4j-0.10.9.7-src.zip
ENV PYSPARK_PYTHON=python3

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    procps \
    python3 \
    python3-pip \
    python3-dev \
    ssh \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL "https://archive.apache.org/dist/hadoop/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz" \
    | tar -xz -C /opt \
    && ln -s "/opt/hadoop-${HADOOP_VERSION}" "${HADOOP_HOME}"

RUN curl -fsSL "https://archive.apache.org/dist/spark/spark-${SPARK_VERSION}/spark-${SPARK_VERSION}-bin-hadoop3.tgz" \
    | tar -xz -C /opt \
    && ln -s "/opt/spark-${SPARK_VERSION}-bin-hadoop3" "${SPARK_HOME}"

COPY requirements.txt /tmp/requirements.txt
RUN pip3 install --no-cache-dir --break-system-packages -r /tmp/requirements.txt

COPY docker/config/core-site.xml ${HADOOP_CONF_DIR}/core-site.xml
COPY docker/config/hdfs-site.xml ${HADOOP_CONF_DIR}/hdfs-site.xml
COPY docker/config/yarn-site.xml ${HADOOP_CONF_DIR}/yarn-site.xml
COPY docker/config/mapred-site.xml ${HADOOP_CONF_DIR}/mapred-site.xml
COPY docker/config/spark-defaults.conf ${SPARK_CONF_DIR}/spark-defaults.conf
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh \
    && mkdir -p /hadoop/dfs/name /hadoop/dfs/data /opt/spark/spark-events /workspace

WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
EOF

write_if_missing "docker/entrypoint.sh" <<'EOF'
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
EOF
chmod +x docker/entrypoint.sh

# 4. Hadoop & Spark configs
write_if_missing "docker/config/core-site.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <property>
    <name>fs.defaultFS</name>
    <value>hdfs://namenode:8020</value>
  </property>
  <property>
    <name>hadoop.tmp.dir</name>
    <value>/tmp/hadoop-tmp</value>
  </property>
</configuration>
EOF

write_if_missing "docker/config/hdfs-site.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <property>
    <name>dfs.replication</name>
    <value>2</value>
  </property>
  <property>
    <name>dfs.namenode.name.dir</name>
    <value>file:///hadoop/dfs/name</value>
  </property>
  <property>
    <name>dfs.datanode.data.dir</name>
    <value>file:///hadoop/dfs/data</value>
  </property>
  <property>
    <name>dfs.namenode.datanode.registration.ip-hostname-check</name>
    <value>false</value>
  </property>
</configuration>
EOF

write_if_missing "docker/config/yarn-site.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <property>
    <name>yarn.resourcemanager.hostname</name>
    <value>resourcemanager</value>
  </property>
  <property>
    <name>yarn.nodemanager.aux-services</name>
    <value>mapreduce_shuffle</value>
  </property>
  <property>
    <name>yarn.nodemanager.bind-host</name>
    <value>0.0.0.0</value>
  </property>
  <property>
    <name>yarn.resourcemanager.bind-host</name>
    <value>0.0.0.0</value>
  </property>
  <property>
    <name>yarn.nodemanager.vmem-check-enabled</name>
    <value>false</value>
  </property>
  <property>
    <name>yarn.nodemanager.resource.memory-mb</name>
    <value>2048</value>
  </property>
  <property>
    <name>yarn.scheduler.maximum-allocation-mb</name>
    <value>2048</value>
  </property>
</configuration>
EOF

write_if_missing "docker/config/mapred-site.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <property>
    <name>mapreduce.framework.name</name>
    <value>yarn</value>
  </property>
  <property>
    <name>yarn.app.mapreduce.am.env</name>
    <value>HADOOP_MAPRED_HOME=/opt/hadoop</value>
  </property>
  <property>
    <name>mapreduce.map.env</name>
    <value>HADOOP_MAPRED_HOME=/opt/hadoop</value>
  </property>
  <property>
    <name>mapreduce.reduce.env</name>
    <value>HADOOP_MAPRED_HOME=/opt/hadoop</value>
  </property>
</configuration>
EOF

write_if_missing "docker/config/spark-defaults.conf" <<'EOF'
spark.master                     spark://spark-master:7077
spark.eventLog.enabled           true
spark.eventLog.dir               hdfs://namenode:8020/spark-events
spark.history.fs.logDirectory    hdfs://namenode:8020/spark-events
spark.serializer                 org.apache.spark.serializer.KryoSerializer
EOF

# 5. Source & placeholder files
write_if_missing "src/mapreduce/mapper.py" <<'EOF'
#!/usr/bin/env python3
import sys

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    # TODO: Implement MapReduce mapper logic
    print(f"{line}\t1")
EOF
chmod +x src/mapreduce/mapper.py

write_if_missing "src/mapreduce/reducer.py" <<'EOF'
#!/usr/bin/env python3
import sys

current_key = None
total = 0

for line in sys.stdin:
    line = line.strip()
    if not line or "\t" not in line:
        continue
    key, val = line.split("\t", 1)
    try:
        count = int(val)
    except ValueError:
        continue

    if key == current_key:
        total += count
    else:
        if current_key is not None:
            print(f"{current_key}\t{total}")
        current_key = key
        total = count

if current_key is not None:
    print(f"{current_key}\t{total}")
EOF
chmod +x src/mapreduce/reducer.py

write_if_missing "src/utils/timers.py" <<'EOF'
import time
from contextlib import contextmanager


@contextmanager
def measure_time(label: str):
    start = time.perf_counter()
    yield
    elapsed = time.perf_counter() - start
    print(f"[TIMER] {label}: {elapsed:.4f}s")
EOF

for py_stub in \
  "src/spark/clean_eda.py" \
  "src/spark/benchmark.py" \
  "src/spark/advanced_analytics.py"
do
  write_if_missing "$py_stub" <<'EOF'
from pyspark.sql import SparkSession


def main():
    spark = SparkSession.builder.appName("BDAProject").getOrCreate()
    try:
        # TODO: Implement pipeline step
        pass
    finally:
        spark.stop()


if __name__ == "__main__":
    main()
EOF
done

write_if_missing "notebooks/bda_pipeline.ipynb" <<'EOF'
{
 "cells": [
  {
   "cell_type": "markdown",
   "metadata": {},
   "source": [
    "# Big Data Analytics End-to-End Pipeline"
   ]
  }
 ],
 "metadata": {
  "kernelspec": {
   "display_name": "Python 3",
   "language": "python",
   "name": "python3"
  },
  "language_info": {
   "name": "python",
   "version": "3.10.0"
  }
 },
 "nbformat": 4,
 "nbformat_minor": 4
}
EOF

touch data/raw/.gitkeep data/processed/.gitkeep logs/.gitkeep

echo "Done! Repository structure initialized."