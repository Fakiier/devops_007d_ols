# Etapa base: descarga dependencias y copia el codigo (se reutiliza en las demas etapas)
FROM maven:3.10.0-eclipse-temurin-27 AS base
WORKDIR /app
COPY pom.xml .
RUN mvn dependency:go-offline -B
COPY src ./src

# Etapa de pruebas: ejecuta las pruebas unitarias y la cobertura minima de JaCoCo
# dentro del contenedor. El CI la construye con --target test; si una prueba falla,
# la construccion falla y la imagen no se publica.
FROM base AS test
RUN mvn -B test

# Etapa de compilacion: genera el .jar (las pruebas ya corrieron en la etapa test)
FROM base AS build
RUN mvn clean package -DskipTests -B

# Imagen final: solo el JRE y el .jar, ejecutado con un usuario sin privilegios
FROM eclipse-temurin:21-jre
WORKDIR /app
RUN useradd -r -u 1001 appuser && mkdir -p /app/logs && chown -R appuser /app
COPY --from=build --chown=appuser /app/target/*.jar app.jar
USER appuser
EXPOSE 9095
ENTRYPOINT ["java","-jar","app.jar"]
