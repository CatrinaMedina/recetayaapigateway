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

## Arquitectura desplegada en AWS

La solución utiliza dos instancias EC2 organizadas mediante Docker Swarm, con una red overlay para la comunicación entre servicios.

| Componente | Nodo | Réplicas habituales |
|---|---|---:|
| MySQL 8.4 | Manager | 1 |
| Recetas | Manager | 1 |
| Inventario | Manager | 1 |
| API Gateway | Worker | 1 |
| Eureka | Worker | 1 |
| Usuarios | Worker | 1 |
| Dispensación | Worker | 1 |

La arquitectura integra los siguientes servicios:

- AWS EC2: infraestructura de ejecución de los contenedores.
- Docker Swarm: orquestación y escalamiento de servicios.
- AWS API Gateway: acceso HTTPS externo mediante integracion AWS_PROXY.
- AWS Lambda recetaya-api-proxy: intermediario entre AWS API Gateway y Spring API Gateway dentro de la VPC.
- AWS SQS: comunicación asíncrona para solicitudes de reserva.
- AWS Lambda recetaya-reserva: procesamiento asincrono de reservas de medicamentos.
- Amazon CloudWatch: registros de ejecución de Lambda.
- Amazon S3: almacenamiento de artefactos generados por CI/CD.
- AWS Systems Manager: ejecución remota del despliegue.
- GitHub Actions: automatización de compilación, pruebas y despliegue.

## Configuraciones complementarias de AWS

- docker-compose.ec2.yml: limites de memoria.
- docker-compose.aws.yml: integracion con SQS.
- docker-compose.lambda.yml: conectividad privada de Recetas e Inventario.
- docker-compose.proxy.yml: conectividad privada del Gateway.

Estos archivos corresponden al despliegue previo mediante Docker Compose.
El despliegue final utiliza docker-compose.swarm.yml.

## Despliegue mediante Docker Swarm

El archivo docker-compose.swarm.yml define la distribución de servicios, restricciones de ubicación, réplicas, red overlay y almacenamiento persistente.

Requisitos previos:

- Dos instancias EC2 con Docker instalado.
- Un nodo manager y un nodo worker incorporados al Swarm.
- Imágenes Docker disponibles localmente en los nodos correspondientes.
- Volumen externo recetaya-ev3_mysql_data disponible en el manager, con las bases de datos y usuarios requeridos.
- Variables de entorno configuradas.
- Recursos AWS, permisos IAM y conectividad privada configurados.

Las imágenes deben construirse previamente y transferirse al worker cuando corresponda mediante docker save y docker load.

En el nodo manager, preparar las variables de entorno:

```bash
set -a
source ./.env
set +a
```

Para una instalación inicial con la imagen base disponible:

```bash
export INVENTARIO_IMAGE=recetaya-inventario:ev3
```

Para actualizar un stack existente, conservar la imagen actualmente desplegada:

```bash
export INVENTARIO_IMAGE=$(sudo docker service inspect recetaya_inventario --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}')
```

Validar la configuración y desplegar desde el manager:

```bash
sudo --preserve-env docker stack config -c docker-compose.swarm.yml > /dev/null
sudo --preserve-env docker stack deploy --resolve-image never -c docker-compose.swarm.yml recetaya
sudo docker node ls
sudo docker stack services recetaya
```

## Escalamiento horizontal

Se comprobó el escalamiento del API Gateway desde una hasta dos réplicas:

```bash
sudo docker service scale recetaya_apigateway=2
```

Durante la prueba se obtuvieron cinco respuestas HTTP 200 mediante el acceso autenticado a la API.

Posteriormente se restableció una réplica y se verificó nuevamente la disponibilidad del servicio:

```bash
sudo docker service scale recetaya_apigateway=1
```

Las dos réplicas se ejecutaron en el worker según las restricciones de ubicación configuradas.

## Integración y despliegue continuo

El microservicio Inventario dispone de un pipeline CI/CD implementado mediante GitHub Actions.

Repositorio:
https://github.com/CatrinaMedina/recetayainventario/tree/feature/ev3

El workflow se encuentra en .github/workflows/ci-cd.yml.

La ejecución incluye:

1. Obtención del código fuente.
2. Configuración de Java 17.
3. Compilación y pruebas mediante Maven clean verify.
4. Generación y publicación del artefacto JAR.
5. Autenticación en AWS mediante GitHub Secrets.
6. Almacenamiento del JAR en Amazon S3.
7. Ejecución remota mediante AWS Systems Manager.
8. Construcción de una nueva imagen Docker.
9. Actualización del servicio Inventario en Docker Swarm.
10. Verificación de la imagen desplegada y respuesta HTTP 200.

El despliegue continuo se activa mediante commits en la rama feature/ev3. El workflow incorpora recuperación de la imagen anterior ante fallos del despliegue.

La ejecución exitosa verificada registró 26 segundos para build-test y 42 segundos para deploy.

Las credenciales temporales de AWS Academy deben mantenerse vigentes para ejecutar el despliegue.

## Procesamiento asíncrono

El microservicio Recetas publica solicitudes en la cola recetaya-reservas de AWS SQS.

La función recetaya-reserva consume los mensajes, realiza la reserva en Inventario y actualiza el estado de la receta.

El farmacéutico puede posteriormente registrar y confirmar la dispensación mediante los endpoints correspondientes.

## Resultados de las pruebas funcionales

Prueba integral realizada el 3 de diciembre de 2026 utilizando la receta 2 y la dispensación 2.

| Operación | Resultado |
|---|---|
| Autenticación mediante JWT | Exitosa |
| Creación de receta | HTTP 201 |
| Publicación y consumo de mensaje SQS | Exitosos |
| Ejecución de Lambda | Confirmada en CloudWatch |
| Reserva de medicamentos | RESERVADA |
| Creación de dispensación | HTTP 201 |
| Confirmación de dispensación | HTTP 200 |
| Estado final de dispensación | CONFIRMADA |
| Estado final de receta | DISPENSADA |
| Escalamiento del API Gateway | Verificado |
| Despliegue continuo de Inventario | Exitoso |

### Validación del inventario

| Etapa | Stock disponible | Stock reservado |
|---|---:|---:|
| Inicial | 95 | 0 |
| Reserva | 93 | 2 |
| Dispensación | 93 | 0 |

La ejecución de Lambda registró la reserva de la receta 2, con una duración de 1607,82 ms y un consumo máximo de memoria de 128 MB sobre 512 MB configurados.

## Seguridad

- Autenticación JWT y autorización por roles.
- Control de rutas externas mediante API Gateway.
- Comunicación entre servicios mediante redes privadas.
- Restricción de puertos mediante grupos de seguridad de AWS.
- Variables sensibles excluidas del repositorio.
- Credenciales de CI/CD administradas mediante GitHub Secrets.
- Bloqueo de acceso público en el bucket S3 de despliegue.

El archivo .env.example contiene únicamente una plantilla de configuración. Las contraseñas, tokens y llaves privadas no deben incorporarse al repositorio.

## Estado de implementación

La solución se encuentra desplegada y probada en AWS mediante Docker Swarm.

Se verificaron la comunicación entre microservicios, la autenticación, el escalamiento horizontal, el procesamiento asíncrono con SQS y Lambda, el despliegue continuo de Inventario y el flujo integral de creación, reserva y dispensación de una receta.

El entorno utiliza recursos académicos de AWS Academy y requiere credenciales temporales vigentes.

## Script de inicializacion y administracion de Docker Swarm

El archivo scripts/swarm.sh centraliza las operaciones de
inicializacion, incorporacion de nodos, validacion, despliegue
y consulta del cluster.

### Inicializar el manager

Desde el nodo manager:

    bash scripts/swarm.sh manager 172.31.8.30

### Incorporar un worker

Obtener el token desde el manager:

    sudo docker swarm join-token -q worker

Desde el nodo worker, con el repositorio disponible:

    bash scripts/swarm.sh worker 172.31.8.30

El script solicita el token de forma interactiva.
El token no debe almacenarse en GitHub.

### Validar la configuracion

Desde el manager, con el archivo .env configurado:

    bash scripts/swarm.sh validate

### Desplegar los servicios

Con las imagenes disponibles en los nodos correspondientes
y el volumen persistente previamente preparado:

    bash scripts/swarm.sh deploy

El script conserva la imagen de Inventario desplegada por CI/CD.

### Consultar el estado del cluster

    bash scripts/swarm.sh status

### Resultados de validacion

El 4 de diciembre de 2026 se verifico:

- Sintaxis Bash del script.
- Configuracion del archivo Docker Compose para Swarm.
- Dos nodos en estado Ready y Active.
- Manager en estado Leader.
- Siete servicios con replicas 1/1.
- Conservacion de la imagen de Inventario generada por CI/CD.

Las operaciones de inicializacion y despliegue del nuevo script
no se ejecutaron nuevamente para evitar alterar el cluster existente.


### Incorporar un manager adicional

Desde un manager existente, obtener el token de incorporación:

    sudo docker swarm join-token manager

Desde el nuevo nodo, ejecutar el comando generado:

    sudo docker swarm join --token TOKEN_MANAGER 172.31.8.30:2377

Verificar la incorporación desde el manager:

    sudo docker node ls

El token debe mantenerse privado. Para mantener el quorum y tolerar
fallos de un manager, se recomienda utilizar tres nodos manager.

El entorno académico actual utiliza un manager y un worker.
La incorporación de managers adicionales se documenta como
procedimiento de administración, pero no se ha ejecutado.
