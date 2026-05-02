#!/bin/bash
# Crea el directorio con permisos 777 si no existe
mkdir -m 777 -p ./storage-data ./pgdata

# Levanta los contenedores
docker compose up -d