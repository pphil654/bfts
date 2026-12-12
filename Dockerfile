# ---------- Stage 1: build ----------
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app

# Cache dependencies first
COPY pom.xml .
RUN mvn -B -q dependency:go-offline

COPY src ./src
# Tests need a live MySQL database, so skip them in the image build
RUN mvn -B -q clean package -DskipTests

# ---------- Stage 2: run ----------
FROM eclipse-temurin:17-jre
WORKDIR /app

RUN useradd --system --no-create-home bfts
COPY --from=build /app/target/bfts-0.0.1-SNAPSHOT.jar app.jar
COPY start.sh start.sh
RUN sed -i 's/\r$//' start.sh && chmod +x start.sh
USER bfts

ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=70 -XX:+UseSerialGC -Xss512k"
EXPOSE 8080
ENTRYPOINT ["/app/start.sh"]
