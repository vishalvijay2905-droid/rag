# ────────────────────────────────────────────────────────────
# Stage 1: deps
# ────────────────────────────────────────────────────────────
FROM node:20-alpine AS deps
# faiss-node is a native addon; needs build tools
RUN apk add --no-cache python3 make g++ libc6-compat

WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm ci --ignore-scripts

# Build native modules separately so they compile for the target arch
RUN npm rebuild faiss-node --build-from-source

# ────────────────────────────────────────────────────────────
# Stage 2: builder
# ────────────────────────────────────────────────────────────
FROM node:20-alpine AS builder
WORKDIR /app

COPY --from=deps /app/node_modules ./node_modules
COPY . .

# Generate Prisma client
RUN npx prisma generate

ENV NEXT_TELEMETRY_DISABLED=1
RUN npm run build

# ────────────────────────────────────────────────────────────
# Stage 3: runner
# ────────────────────────────────────────────────────────────
FROM node:20-alpine AS runner
WORKDIR /app

RUN apk add --no-cache libc6-compat

ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1

# Non-root user
RUN addgroup --system --gid 1001 nodejs
RUN adduser --system --uid 1001 nextjs

# Standalone output
COPY --from=builder /app/.next/standalone ./
COPY --from=builder /app/.next/static ./.next/static
COPY --from=builder /app/public ./public

# Prisma client + migrations
COPY --from=builder /app/node_modules/.prisma ./node_modules/.prisma
COPY --from=builder /app/node_modules/@prisma ./node_modules/@prisma
COPY --from=builder /app/prisma ./prisma

# faiss-node native binary
COPY --from=builder /app/node_modules/faiss-node ./node_modules/faiss-node

# Data directory (mount a volume here in production)
RUN mkdir -p /app/data/uploads /app/data/faiss && chown -R nextjs:nodejs /app/data
ENV DATA_DIR=/app/data

USER nextjs

EXPOSE 3000
ENV PORT=3000
ENV HOSTNAME="0.0.0.0"

CMD ["node", "server.js"]
