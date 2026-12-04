# SmartPark backend - slika za Docker Compose (spec. 6.1)
# 1) build: Maven pravi izvrsni jar (testovi se pokrecu posebno, "mvn test")
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml .
RUN mvn -q -B dependency:go-offline
COPY src ./src
RUN mvn -q -B -DskipTests package

# 2) runtime: samo JRE i jar, bez root korisnika
FROM eclipse-temurin:21-jre
RUN useradd --system --uid 1001 smartpark
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
USER smartpark
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
