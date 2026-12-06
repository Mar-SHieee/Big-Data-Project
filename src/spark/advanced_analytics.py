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
