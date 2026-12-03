RUN_DIR := tmp/dev
API_PORT := 3000
WEB_PORT := 3001
DB_PORT := 5433

listening = lsof -nP -t -iTCP:$(1) -sTCP:LISTEN

.PHONY: dev-server-start dev-server-stop

dev-server-start:
	@mkdir -p $(RUN_DIR)
	@if nc -z localhost $(DB_PORT) 2>/dev/null; then \
		echo "Postgres: already listening on $(DB_PORT)"; \
	else \
		docker compose up -d --wait db; \
	fi
	@if $(call listening,$(API_PORT)) >/dev/null; then \
		echo "Rails:    already listening on $(API_PORT)"; \
	else \
		(cd api && nohup bin/rails server -p $(API_PORT) < /dev/null > ../$(RUN_DIR)/api.log 2>&1 & echo $$! > $(RUN_DIR)/api.pid); \
		echo "Rails:    starting, log in $(RUN_DIR)/api.log"; \
	fi
	@if $(call listening,$(WEB_PORT)) >/dev/null; then \
		echo "Next.js:  already listening on $(WEB_PORT)"; \
	else \
		(cd web && nohup pnpm dev < /dev/null > ../$(RUN_DIR)/web.log 2>&1 & echo $$! > $(RUN_DIR)/web.pid); \
		echo "Next.js:  starting, log in $(RUN_DIR)/web.log"; \
	fi
	@for i in $$(seq 1 60); do \
		curl -sf -o /dev/null http://localhost:$(API_PORT)/up && curl -sf -o /dev/null http://localhost:$(WEB_PORT)/ && break; \
		sleep 1; \
	done; \
	if curl -sf -o /dev/null http://localhost:$(API_PORT)/up && curl -sf -o /dev/null http://localhost:$(WEB_PORT)/; then \
		echo "Ready:    http://localhost:$(WEB_PORT) (API on http://localhost:$(API_PORT))"; \
	else \
		echo "Not ready after 60s; check $(RUN_DIR)/api.log and $(RUN_DIR)/web.log"; exit 1; \
	fi

dev-server-stop:
	@for name in api web; do \
		if [ -f $(RUN_DIR)/$$name.pid ]; then \
			kill $$(cat $(RUN_DIR)/$$name.pid) 2>/dev/null || true; \
			rm -f $(RUN_DIR)/$$name.pid; \
		fi; \
	done
	@for port in $(API_PORT) $(WEB_PORT); do \
		pids=$$($(call listening,$$port)); \
		if [ -n "$$pids" ]; then kill $$pids && echo "Stopped the server on $$port"; fi; \
	done
	@echo "Postgres is left running; stop it with: docker compose down"
