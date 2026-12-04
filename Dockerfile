FROM eclipse-temurin:17-jre

WORKDIR /app

COPY target/recetayaapigateway-0.0.1-SNAPSHOT.jar app.jar

EXPOSE 8080

USER 10001:10001

ENTRYPOINT ["java", "-jar", "app.jar"]
