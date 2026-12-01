# Trabalho Prático — Estrutura com Docker Compose

**Instituição:** PUC Minas  
**Curso:** Pós-graduação em Engenharia de IA e MLOps  
**Disciplina:** Contêineres & Orquestração  
**Aluno:** Túllio Maciel da Silva

## Objetivo

Conteinerizar o [Guess Game](https://github.com/fams/guess_game) com PostgreSQL, duas instâncias do backend Flask e um NGINX responsável pelo balanceamento de carga e pelo frontend React. O código original das aplicações foi preservado. A referência utilizada foi o commit `2c159435e19104f7453e2e6001373ba891487de1`.

## Arquitetura

```mermaid
flowchart LR
    U[Usuário] -->|localhost:8080| N[NGINX + React]
    N -->|round robin| B1[Flask backend1]
    N -->|round robin| B2[Flask backend2]
    B1 --> P[(PostgreSQL)]
    B2 --> P
    V[(Volume persistente)] --- P
```

| Serviço | Imagem padrão | Função |
|---|---|---|
| `frontend` | `guess-game-frontend:1.0.0` | Build React com Node 18, arquivos estáticos e proxy NGINX |
| `backend1`, `backend2` | `guess-game-backend:1.0.0` | Aplicação Flask em Python 3.12 |
| `postgres` | `postgres:16.6-alpine` | Armazenamento dos jogos |

### Decisões de projeto

- O NGINX encaminha `/create`, `/guess/<id>` e `/health` aos backends em round robin. Seu log registra o upstream utilizado.
- A rede `frontend` recebe o tráfego público. A rede interna `backend` conecta NGINX, Flask e PostgreSQL; o banco e os backends não publicam portas no host.
- O volume nomeado `guess-game-postgres-data` mantém os dados após a recriação dos containers.
- Todos os serviços usam `restart: unless-stopped`, `init: true` e healthchecks quando aplicável.
- O segundo backend aguarda o primeiro ficar saudável, evitando disputa na criação inicial da tabela.
- O entrypoint do backend detecta indisponibilidade ou reinício do PostgreSQL e reinicia o Flask para renovar sua conexão, sem alterar a aplicação original.
- As imagens possuem versões explícitas; nenhuma utiliza `latest`.

## Pré-requisitos

- Git;
- Docker Desktop em execução;
- Docker Compose v2 (`docker compose`).

Python, Node e PostgreSQL não precisam ser instalados no host.

## Instalação e execução

```bash
git clone https://github.com/tulliomaciel/trabalho-unidade-1-docker.git
cd trabalho-unidade-1-docker
docker compose up -d --build
```

O comando interativo solicitado no enunciado também funciona:

```bash
docker compose up
```

Acesse o jogo em **http://localhost:8080**. Na página *Maker*, crie o jogo e anote o identificador. Na página *Breaker*, informe esse identificador e faça a tentativa.

## Operação

```bash
# Estado dos serviços
docker compose ps

# Logs; o log do frontend mostra o backend escolhido
docker compose logs -f
docker compose logs frontend

# Parar e remover containers e redes, preservando os dados
docker compose down

# Iniciar novamente
docker compose up -d
```

`docker compose down -v` também remove o volume e apaga os jogos. Use essa opção apenas quando a perda dos dados for intencional.

## Atualização dos componentes

As imagens são parametrizadas por variáveis de ambiente ou por um arquivo `.env` local, que não é versionado. Imagens construídas localmente precisam de `docker compose build`; trocar somente o nome da tag não altera seu conteúdo.

### Backend

```powershell
$env:BACKEND_IMAGE = "guess-game-backend:1.1.0"
docker compose build backend1
docker compose up -d --no-deps --force-recreate backend1 backend2
```

### Frontend e NGINX

```powershell
$env:FRONTEND_IMAGE = "guess-game-frontend:1.1.0"
docker compose build frontend
docker compose up -d --no-deps --force-recreate frontend
```

### PostgreSQL

```powershell
$env:POSTGRES_IMAGE = "postgres:16.7-alpine"
docker compose pull postgres
docker compose up -d --no-deps --force-recreate postgres
```

O monitor dos backends detecta a nova instância do banco e renova as conexões automaticamente. Antes de atualizar, faça backup. Mudanças de versão principal do PostgreSQL exigem migração com dump/restore ou `pg_upgrade`; não basta trocar a tag.

As imagens-base também podem ser alteradas pelas variáveis `PYTHON_IMAGE`, `NODE_IMAGE` e `NGINX_IMAGE`. Para imagens publicadas em um registro, use `docker compose pull` antes de recriar o serviço.

## Verificação

```bash
docker compose config
docker compose build
docker compose up -d
docker compose ps
```

Fluxo básico da API pelo NGINX:

```powershell
$game = Invoke-RestMethod -Method Post -Uri http://localhost:8080/create -ContentType application/json -Body '{"password":"docker"}'
Invoke-RestMethod -Method Post -Uri "http://localhost:8080/guess/$($game.game_id)" -ContentType application/json -Body '{"guess":"docker"}'
```

Para observar o balanceamento, faça requisições sucessivas a `http://localhost:8080/health` e consulte `docker compose logs frontend`. Os registros `upstream=<ip>:5000` devem alternar entre os dois backends.

## Resultados validados

- configuração e builds aprovados;
- quatro containers saudáveis;
- jogo completo aprovado pela interface e pela API;
- balanceamento confirmado entre os dois backends;
- reinício automático de backend, NGINX e PostgreSQL;
- recuperação automática dos backends após falha do banco;
- persistência confirmada após recriação dos containers;
- testes unitários originais aprovados;
- reprodução aprovada a partir de um clone do repositório público.

## Atribuição

Aplicação original: [fams/guess_game](https://github.com/fams/guess_game). O README original declara licenciamento MIT, embora o commit utilizado não contenha o arquivo `LICENSE`. Esta entrega preserva a atribuição e a lógica original.
