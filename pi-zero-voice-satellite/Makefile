# Shortcuts for running Linux Voice Assistant with Docker Compose.
# install.sh copies this into ~/linux-voice-assistant next to docker-compose.yml.
#
#   make up         start (or apply .env changes)
#   make update     pull the newest image and restart
#   make down       stop
#   make restart    restart without recreating
#   make logs       follow the logs
#   make status     show errors from the last 24 hours (CONTAINER=name1,name2)

CONTAINER ?= $(shell docker compose ps -q linux-voice-assistant 2>/dev/null)

up:
	docker compose up -d

update:
	-docker compose pull 2>&1
	$(MAKE) up
	docker image prune -f > /dev/null 2>&1

down:
	docker compose down --remove-orphans

restart:
	docker compose restart

logs:
	docker compose logs -f

clean:
	docker system prune -a -f

status:
	@containers="$(CONTAINER)"; \
	IFS=','; \
	for raw in $$containers; do \
		container=$$(echo $$raw | xargs); \
		echo "=== Checking logs for container: $$container ==="; \
		docker logs $$container --since 24h 2>&1 | \
		awk '/^[0-9]{4}-[0-9]{2}-[0-9]{2}/ {if (entry) print entry; entry=$$0; next} {entry = entry "\n" $$0} END {if (entry) print entry}' | \
		grep -i 'error' -B 2 -A 10 || echo "No errors found in $$container"; \
		echo ""; \
	done

.PHONY: up update down restart logs clean status
