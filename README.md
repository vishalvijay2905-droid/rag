# Project 1 — PDFChat RAG Assistant

A production-quality RAG (Retrieval-Augmented Generation) application. Authenticated users upload PDFs and chat with them using AI. Answers are grounded in the document and include page-level source citations.

---

## Tech Stack

| Layer | Technology |
|---|---|
| Framework | Next.js 15 (App Router), TypeScript |
| Styling | TailwindCSS, shadcn/ui |
| Authentication | Clerk |
| AI / Embeddings | LangChain + Gemini 2.0 Flash (`gemini-2.0-flash`) |
| Embeddings Model | `text-embedding-004` via `@langchain/google-genai` |
| Vector Search | FAISS (`faiss-node`) — on-disk per-document index files |
| Database | Prisma + SQLite (zero-server, fully local) |
| Streaming | Native `ReadableStream` in Route Handler |

---

## Features

- Sign up / Login / Logout via Clerk
- Upload PDFs (drag-and-drop, max 20 MB)
- Automatic text extraction, chunking, and embedding
- FAISS vector index built per document
- Streaming AI chat answers (token-by-token)
- Top-5 chunk retrieval per query with page citations
- Multiple chat sessions per document
- Persistent chat history
- Delete documents (cascades chunks, sessions, messages, FAISS index)

---

## Prerequisites

- Node.js 20+
- [Clerk account](https://clerk.com) — free tier works
- [Google AI Studio API key](https://aistudio.google.com/app/apikey) — Gemini
- Visual Studio Build Tools (Windows) for `faiss-node` native compilation

---

## Setup & Run

### 1. Install dependencies

```powershell
cd C:\Users\harinv\rag-pdf-chat
npm install
```

> `faiss-node` is a native C++ addon. On Windows, install **Visual Studio Build Tools** (Desktop development with C++ workload) before running `npm install`.

### 2. Configure environment

```powershell
copy .env.example .env
```

Fill in `.env`:

```env
DATABASE_URL="file:./prisma/dev.db"

NEXT_PUBLIC_CLERK_PUBLISHABLE_KEY=pk_test_...
CLERK_SECRET_KEY=sk_test_...
NEXT_PUBLIC_CLERK_SIGN_IN_URL=/sign-in
NEXT_PUBLIC_CLERK_SIGN_UP_URL=/sign-up
NEXT_PUBLIC_CLERK_AFTER_SIGN_IN_URL=/dashboard
NEXT_PUBLIC_CLERK_AFTER_SIGN_UP_URL=/dashboard

GOOGLE_API_KEY=AIza...

DATA_DIR=./data
```

### 3. Database & data directories

```powershell
npx prisma migrate dev --name init
npm run db:seed
mkdir data\uploads
mkdir data\faiss
```

### 4. Run

```powershell
npm run dev
```

Open [http://localhost:3000](http://localhost:3000)

---

## How It Works

```
Upload flow:
  Browser → uploadDocumentAction (Server Action)
          → PDFLoader + RecursiveCharacterTextSplitter
          → Save chunks to SQLite (DocumentChunk)
          → Gemini text-embedding-004 → FaissStore
          → Save index to data/faiss/<documentId>/
          → Document.status = "READY"

Chat flow:
  Browser → POST /api/chat (Route Handler)
          → FaissStore.load → similaritySearch(query, 5)
          → Build prompt with top-5 chunks as context
          → gemini-2.0-flash streaming
          → ReadableStream → client (token by token)
          → X-Sources header carries page citations
          → Persist messages to SQLite after stream ends
```

---

## Project Structure

```
src/
  app/
    api/chat/route.ts        Streaming chat route handler
    dashboard/               Notes layout + document grid
    dashboard/[documentId]/  Chat page per document
    sign-in/, sign-up/       Clerk auth pages
  components/
    ui/                      shadcn/ui primitives
    layout/                  Navbar, Sidebar
    documents/               UploadDialog, DeleteDialog
    chat/                    ChatArea, MessageItem, ChatInput, SessionList
  lib/
    prisma.ts                Prisma singleton
    gemini.ts                Gemini chat + embedding factories
    faiss.ts                 FAISS index helpers (save / load / delete)
    user.ts                  Clerk → SQLite lazy sync
    utils.ts                 Helpers + ActionResult type
  services/
    document.service.ts      Full PDF processing pipeline
    embedding.service.ts     FAISS similarity search
    chat.service.ts          Session + message CRUD
  actions/
    document.actions.ts      Server Actions for document operations
    chat.actions.ts          Server Actions for sessions/messages
prisma/
  schema.prisma              SQLite schema (User, Document, DocumentChunk, ChatSession, Message)
  seed.ts                    Demo seed
data/                        Gitignored — uploads + FAISS indexes
```

---

## Database Schema

| Model | Key fields |
|---|---|
| `User` | clerkId (unique), email, name |
| `Document` | userId, title, fileName, filePath, status, pageCount, chunkCount |
| `DocumentChunk` | documentId, content, chunkIndex, page |
| `ChatSession` | userId, documentId, title |
| `Message` | sessionId, role, content, sources (JSON) |

All relations use cascade delete.

---

## Available Scripts

| Script | Description |
|---|---|
| `npm run dev` | Start dev server |
| `npm run build` | Production build |
| `npm run start` | Start production server |
| `npx prisma migrate dev` | Run DB migrations |
| `npm run db:seed` | Seed demo data |
| `npm run db:studio` | Open Prisma Studio GUI |

---

## Docker

```powershell
docker build -t rag-pdf-chat .
docker run -p 3000:3000 `
  -e DATABASE_URL="file:/app/data/dev.db" `
  -e NEXT_PUBLIC_CLERK_PUBLISHABLE_KEY="pk_live_..." `
  -e CLERK_SECRET_KEY="sk_live_..." `
  -e NEXT_PUBLIC_CLERK_SIGN_IN_URL="/sign-in" `
  -e NEXT_PUBLIC_CLERK_SIGN_UP_URL="/sign-up" `
  -e NEXT_PUBLIC_CLERK_AFTER_SIGN_IN_URL="/dashboard" `
  -e NEXT_PUBLIC_CLERK_AFTER_SIGN_UP_URL="/dashboard" `
  -e GOOGLE_API_KEY="AIza..." `
  -e DATA_DIR="/app/data" `
  -v C:\your\host\data:/app/data `
  rag-pdf-chat

# Run migrations inside the container
docker exec <container_id> npx prisma migrate deploy
```

> **Hosting note:** SQLite + FAISS use the local filesystem. Vercel is not suitable. Use Railway, Render, Fly.io, or any VPS with a persistent volume mounted at `/app/data`.

---

## Important Notes

- `faiss-node` requires native build tools. Docker (alpine) handles this via `python3 make g++` in the build stage.
- Upload is synchronous (blocks until FAISS index is ready). For very large PDFs consider a background job queue.
- Gemini `text-embedding-004` is billed per token — each upload embeds all chunks.
