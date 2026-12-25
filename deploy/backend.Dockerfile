# Contesto di build: radice del repository.
FROM node:24-slim
WORKDIR /app
COPY data ./data
COPY backend ./backend
RUN mkdir -p /var/lib/microvolution && chown node:node /var/lib/microvolution
USER node
ENV NODE_ENV=production MV_API_HOST=0.0.0.0 MV_API_PORT=24570 MV_DB=/var/lib/microvolution/microvolution.db
EXPOSE 24570
HEALTHCHECK --interval=15s --timeout=3s CMD ["node", "-e", "fetch('http://127.0.0.1:24570/health').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"]
CMD ["node", "backend/src/main.js"]
