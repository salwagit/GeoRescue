FROM node:20-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm install --include=dev
COPY tsconfig.json ./
COPY src ./src
COPY public ./public
RUN npm run build

FROM node:20-alpine AS runtime
ENV NODE_ENV=production
WORKDIR /app
RUN addgroup -S georescue && adduser -S georescue -G georescue
COPY package*.json ./
RUN npm install --omit=dev
COPY --from=build --chown=georescue:georescue /app/dist ./dist
COPY --from=build --chown=georescue:georescue /app/public ./public
USER georescue
EXPOSE 3000
CMD ["node","dist/main.js"]
