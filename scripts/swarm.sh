#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

case "${1:-}" in

  manager)
    ESTADO=$(sudo docker info --format '{{.Swarm.LocalNodeState}}')

    if [ "$ESTADO" = "inactive" ]; then
      IP="${2:?Indique la IP privada del manager}"
      sudo docker swarm init --advertise-addr "$IP"
    elif [ "$ESTADO" = "active" ] &&
         [ "$(sudo docker info --format '{{.Swarm.ControlAvailable}}')" = "true" ]; then
      echo "Manager ya inicializado"
    else
      echo "El nodo pertenece a otro estado o rol"
      exit 1
    fi
    sudo docker node ls
    ;;

  worker)
    ESTADO=$(sudo docker info --format '{{.Swarm.LocalNodeState}}')

    if [ "$ESTADO" = "inactive" ]; then
      IP="${2:?Indique la IP privada del manager}"

      read -rsp "Token de incorporacion del worker: " TOKEN
      echo

      sudo docker swarm join --token "$TOKEN" "$IP:2377"
      unset TOKEN
    elif [ "$ESTADO" = "active" ] &&
         [ "$(sudo docker info --format '{{.Swarm.ControlAvailable}}')" = "false" ]; then
      echo "Worker ya incorporado; verificar desde el manager"
    else
      echo "El nodo pertenece a otro estado o rol"
      exit 1
    fi
    ;;

  validate|deploy)
    if [ ! -f .env ]; then
      echo "Falta configurar el archivo .env"
      exit 1
    fi

    set -a
    source ./.env
    set +a

    sudo docker volume inspect recetaya-ev3_mysql_data > /dev/null

    if sudo docker service inspect recetaya_inventario > /dev/null 2>&1; then
      export INVENTARIO_IMAGE=$(sudo docker service inspect recetaya_inventario \
        --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}')
    else
      export INVENTARIO_IMAGE="${INVENTARIO_IMAGE:-recetaya-inventario:ev3}"
    fi

    sudo --preserve-env docker stack config \
      -c docker-compose.swarm.yml > /dev/null

    echo "Configuracion Swarm validada correctamente"

    if [ "$1" = "deploy" ]; then
      sudo --preserve-env docker stack deploy \
        --resolve-image never \
        -c docker-compose.swarm.yml recetaya

      sudo docker stack services recetaya
    fi
    ;;

  status)
    sudo docker node ls
    sudo docker stack services recetaya
    ;;

  *)
    echo "Uso:"
    echo "  bash scripts/swarm.sh manager IP_PRIVADA"
    echo "  bash scripts/swarm.sh worker IP_MANAGER"
    echo "  bash scripts/swarm.sh validate"
    echo "  bash scripts/swarm.sh deploy"
    echo "  bash scripts/swarm.sh status"
    exit 1
    ;;

esac
