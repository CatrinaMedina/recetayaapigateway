# RecetaYa - API Gateway

Evaluación Parcial 3 - Java: Diseño y Construcción de Soluciones Nativas en Nube.

## Funcionalidades

- Enrutamiento hacia los microservicios.
- Autenticación JWT y control de acceso por roles.
- Descubrimiento de servicios mediante Eureka.
- Balanceo de carga mediante Spring Cloud LoadBalancer.
- Configuración centralizada de Docker Compose.

## Arquitectura

| Componente | Puerto |
|---|---:|
| API Gateway | 8080 |
| Usuarios | 8081 |
| Recetas | 8082 |
| Inventario | 8083 |
| Dispensación | 8084 |
| Eureka | 8761 |
| MySQL | 3306 |

Los cuatro microservicios de negocio utilizan bases de datos independientes dentro de una instancia MySQL 8.4.

En Docker Compose, únicamente Gateway y Eureka publican puertos en localhost.

## Requisitos

- JDK 17 o compatible.
- Git y Maven Wrapper.
- Docker y Docker Compose.

## Instalación

Clonar los repositorios de RecetaYa utilizando la rama feature/ev3 dentro de un mismo directorio.

Desde el directorio que contiene los repositorios:

```bash
for servicio in apigateway usuarios recetas inventario dispensacion; do
    (
        cd "recetaya$servicio"
        bash mvnw clean package &&
        docker build -t "recetaya-$servicio:ev3" .
    ) || exit 1
done

(
    cd recetayaeureka
    bash ../recetayaapigateway/mvnw clean package &&
    docker build -t recetaya-eureka:ev3 .
)
```

En recetayaapigateway, crear el archivo .env a partir de .env.example y configurar contraseñas seguras y JWT_SECRET en Base64.

```bash
docker compose up -d
docker compose ps
```

## Acceso

- API Gateway: http://localhost:8080
- Eureka: http://localhost:8761

El inicio de sesión se realiza mediante POST /usuarios/login.

Las solicitudes protegidas requieren el encabezado Authorization: Bearer TOKEN_JWT.

## Estado de implementación

Docker Compose, MySQL, Eureka y comunicación REST comprobados localmente.

Integración AWS comprobada. Docker Swarm y CI/CD pendientes.

## Despliegue AWS

Amazon API Gateway recibe solicitudes HTTPS y utiliza la funcion
recetaya-api-proxy para comunicarse con Spring Gateway dentro de la VPC.
Spring Gateway conserva la validacion JWT, los roles y el enrutamiento mediante Eureka.

Archivos complementarios de Docker Compose:

- docker-compose.ec2.yml: limites de memoria.
- docker-compose.aws.yml: integracion SQS.
- docker-compose.lambda.yml: conectividad privada de Recetas e Inventario.
- docker-compose.proxy.yml: conectividad privada del Gateway.

Desde EC2:

```bash
docker compose -f docker-compose.yml -f docker-compose.ec2.yml -f docker-compose.aws.yml -f docker-compose.lambda.yml -f docker-compose.proxy.yml up -d
Las direcciones IP privadas y la URL de SQS deben adaptarse al entorno.
Se requieren las variables de .env, permisos IAM y grupos de seguridad correspondientes.

Pruebas HTTPS: autenticacion correcta, cuatro consultas HTTP 200,
rechazo de token ausente o invalido (401), acceso prohibido por rol (403)
y recurso inexistente o ruta interna rechazada (404).

Docker Swarm y CI/CD permanecen pendientes.
