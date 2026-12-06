# Big Data Analytics Final Project

Multi-node local Docker environment for Hadoop (HDFS, YARN, MapReduce Streaming) and Apache Spark (Standalone, PySpark).

## Quick Start
1. Place dataset files in `data/raw/`.
2. Start the cluster: `docker compose up -d --build`
3. Open a shell on the client node: `docker compose exec client bash`
