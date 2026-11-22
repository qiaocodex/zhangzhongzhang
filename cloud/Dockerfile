FROM node:22-alpine

WORKDIR /app

ENV NODE_ENV=production
ENV PORT=8080

COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund

COPY src ./src
COPY db ./db
COPY web ./web

EXPOSE 8080

USER node

CMD ["node", "src/index.js"]
