#!/bin/bash
# Credentials come from the environment (or a local .env you source first).
# Never hardcode them here: this file lives in a public repo.
: "${MYSQL_ROOT_PASSWORD:?set MYSQL_ROOT_PASSWORD}"
: "${MYSQL_PASSWORD:?set MYSQL_PASSWORD}"

docker container stop mysql-55 && docker container rm mysql-55 & docker run --name mysql-55 \
	-v /opt/mysql5.5-data/:/var/lib/mysql \
	--network="host"\
	-e MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD}" \
	-e MYSQL_USER=desenfirman \
	-e MYSQL_PASSWORD="${MYSQL_PASSWORD}" \
	-d mysql:5.5 \
	--server-id=1 \
  	--log-bin=/var/lib/mysql/mysql-bin.log
