# Trabalho Prático — Estrutura com Docker Compose

**Instituição:** PUC Minas  
**Curso:** Pós-graduação em Engenharia de IA e MLOps  
**Disciplina:** Contêineres & Orquestração  
**Aluno:** Túllio Maciel da Silva

## Objetivo

Este projeto conteineriza o [Guess Game original](https://github.com/fams/guess_game) sem alterar o código-fonte do backend Flask nem do frontend React. A solução reúne PostgreSQL, duas instâncias do backend e um NGINX que serve o frontend e distribui as requisições da API.

O código de referência corresponde ao commit `2c159435e19104f7453e2e6001373ba891487de1` do repositório original.

## Arquitetura

```mermaid
flowchart LR
    U[Usuário] -->|http://localhost:8080| N[NGINX + React]
    N -->|round robin| B1[Flask backend1]
    N -->|round robin| B2[Flask backend2]
    B1 --> P[(PostgreSQL)]
    B2 --> P
    V[(Volume nomeado)] --- P
```

| Serviço | Imagem padrão | Responsabilidade |
|---|---|---|
| `frontend` | `guess-game-frontend:1.0.0` | Build React com Node 18, arquivos estáticos e proxy NGINX |
| `backend1` e `backend2` | `guess-game-backend:1.0.0` | Duas instâncias da aplicação Flask em Python 3.12 |
| `postgres` | `postgres:16.6-alpine` | Persistência compartilhada dos jogos |

O frontend usa uma URL de API vazia no momento do build. Assim, o navegador chama `/create` e `/guess/<id>` na mesma origem; o NGINX encaminha essas rotas ao pool Flask em round robin. O resolvedor DNS interno do Docker é consultado novamente pelo NGINX, permitindo que backends recriados recebam novos endereços.

## Opções de design

- Duas redes bridge separam o tráfego público do tráfego de dados. Somente o NGINX participa da rede `frontend`; NGINX, backends e PostgreSQL participam da rede interna `backend`.
- A porta do PostgreSQL e as portas Flask não são publicadas no host.
- O volume nomeado `guess-game-postgres-data` mantém os dados mesmo após recriar os containers.
- Todos os serviços usam `init: true` e `restart: unless-stopped`. O init encaminha sinais e coleta processos filhos; uma interrupção manual permanece parada, enquanto uma falha do processo da aplicação provoca reinício automático.
- Os healthchecks coordenam a ordem de inicialização. `backend2` aguarda `backend1` ficar saudável, evitando que duas instâncias tentem criar a tabela simultaneamente na primeira execução.
- O entrypoint dos backends monitora a identidade do processo PostgreSQL por `pg_postmaster_start_time()`. Se o banco ficar indisponível ou reiniciar, cada backend encerra o Flask e sai com erro; a política de reinício recria a conexão automaticamente, sem modificar a aplicação.
- O NGINX marca temporariamente uma instância com falha e encaminha requisições futuras à instância disponível. Isso não torna o PostgreSQL altamente disponível: há apenas uma instância do banco.
- Todas as imagens têm versões padrão explícitas, sem a tag `latest`.

## Pré-requisitos

- Git;
- Docker Desktop com o Docker Engine em execução;
- Docker Compose v2 (comando `docker compose`).

Nenhuma instalação local de Python, Node ou PostgreSQL é necessária.

## Instalação e execução

```bash
git clone https://github.com/tulliomaciel/trabalho-unidade-1-docker.git
cd trabalho-unidade-1-docker
docker compose up -d --build
```

O comando solicitado no enunciado também funciona e mantém os logs no terminal:

```bash
docker compose up
```

Após os serviços ficarem saudáveis, acesse:

**http://localhost:8080**

Para usar outra porta no host, por exemplo 8081:

```powershell
$env:APP_PORT = "8081"
docker compose up -d --build
```

## Uso e administração

```bash
# Estado e healthchecks
docker compose ps

# Logs de todos os serviços
docker compose logs -f

# Observar quais backends receberam as requisições
docker compose logs frontend

# Parar e remover containers e redes, preservando os dados
docker compose down

# Subir novamente
docker compose up -d
```

O log do NGINX inclui `upstream=<ip>:5000`. Requisições sucessivas a `/health` devem alternar entre os endereços dos dois backends.

Para remover também os dados do jogo, use `docker compose down -v`. Esse comando apaga definitivamente o volume PostgreSQL deste projeto e não deve ser usado em uma parada normal.

## Atualização independente dos componentes

As versões são parâmetros do Compose. Elas podem ser definidas em um arquivo `.env` local (não versionado) ou como variáveis de ambiente.

### Backend

Depois de alterar somente a infraestrutura ou receber uma nova versão do backend, escolha uma nova tag local e reconstrua apenas a imagem compartilhada pelas duas instâncias:

```powershell
$env:BACKEND_IMAGE = "guess-game-backend:1.1.0"
docker compose build backend1
docker compose up -d --no-deps --force-recreate backend1 backend2
```

Trocar apenas o texto da tag não altera o conteúdo; para código local é necessário executar `docker compose build`. Se a variável apontar para uma imagem previamente publicada em um registro, use `docker compose pull backend1 backend2` antes de recriar os serviços.

### Frontend e NGINX

```powershell
$env:FRONTEND_IMAGE = "guess-game-frontend:1.1.0"
docker compose build frontend
docker compose up -d --no-deps --force-recreate frontend
```

A imagem final do frontend inclui o build React e o NGINX. Alterações em qualquer um deles exigem reconstruir essa imagem.

### Imagens-base

As imagens-base também são parametrizadas: `PYTHON_IMAGE`, `NODE_IMAGE`, `NGINX_IMAGE` e `POSTGRES_IMAGE`. Exemplo de atualização compatível do PostgreSQL dentro da mesma versão principal:

```powershell
$env:POSTGRES_IMAGE = "postgres:16.7-alpine"
docker compose pull postgres
docker compose up -d --no-deps --force-recreate postgres
```

Após a recriação do PostgreSQL, o watchdog detecta a nova identidade do banco e reinicia automaticamente os dois backends para renovar as conexões. O frontend não precisa ser recriado. Antes de qualquer atualização, faça backup dos dados. Uma mudança de versão principal do PostgreSQL não é feita somente trocando a tag: requer procedimento de migração, como dump/restore ou `pg_upgrade`, conforme a documentação oficial da versão escolhida.

## Validação e reprodução dos testes

Valide a definição antes de iniciar:

```bash
docker compose config
docker compose build
docker compose up -d
docker compose ps
```

Teste o fluxo real da API pelo NGINX:

```powershell
$created = Invoke-RestMethod -Method Post -Uri http://localhost:8080/create -ContentType application/json -Body '{"password":"docker"}'
$created
Invoke-RestMethod -Method Post -Uri "http://localhost:8080/guess/$($created.game_id)" -ContentType application/json -Body '{"guess":"docker"}'
```

Teste o balanceamento e consulte a evidência nos logs:

```powershell
1..10 | ForEach-Object { Invoke-RestMethod http://localhost:8080/health }
docker compose logs frontend
```

Para testar reinício automático sem confundir falha com parada manual, encerre o processo Flask filho dentro de um backend e acompanhe a recuperação:

```powershell
docker compose exec backend1 python -c "import glob,os,signal; [os.kill(int(p.split('/')[2]), signal.SIGKILL) for p in glob.glob('/proc/[0-9]*/cmdline') if (lambda x: len(x)>1 and x[1]==b'/usr/local/bin/flask')(open(p,'rb').read().split(b'\0'))]"
docker compose ps
docker compose logs backend1
```

Para testar persistência, crie um jogo, anote o `game_id`, recrie os containers sem `-v` e faça uma tentativa com o mesmo ID:

```bash
docker compose down
docker compose up -d
```

Para verificar a recuperação após uma falha real do PostgreSQL, encerre o processo do banco (não use `docker stop`) e acompanhe os contadores de reinício. O banco e os dois backends devem reiniciar; o jogo salvo deve voltar a responder sem intervenção:

```bash
docker compose exec postgres sh -c 'for f in /proc/[0-9]*/cmdline; do cmd=$(tr "\000" " " < "$f"); if [ "$cmd" = "postgres " ]; then pid=${f#/proc/}; pid=${pid%/cmdline}; kill -9 "$pid"; fi; done'
docker compose ps
docker compose logs postgres backend1 backend2
```

## Estrutura relevante

```text
.
├── Dockerfile.backend
├── docker-compose.yml
├── docker/backend-entrypoint.sh
├── nginx/default.conf
├── frontend/Dockerfile
├── frontend/src/          # fonte original React
├── guess/                 # fonte original Flask
├── repository/            # repositórios originais, inclusive PostgreSQL
└── tests/                 # testes originais
```

## Atribuição

Aplicação original: [fams/guess_game](https://github.com/fams/guess_game). O README original declara licenciamento MIT; o commit de referência não contém um arquivo `LICENSE`. Esta entrega preserva a atribuição e não modifica a lógica da aplicação.

## Resultados verificados

Em 01/12/2026, a stack foi construída e executada no Docker Engine 29.6.1 com Docker Compose 5.1.4. Foram verificados: configuração válida, builds completos, quatro containers saudáveis, frontend e asset JavaScript com HTTP 200, fluxo completo do jogo pela API e pelo navegador, round robin entre os dois backends, reinício automático de backend/NGINX/PostgreSQL e persistência após `docker compose down` seguido de nova subida. Uma falha controlada do PostgreSQL incrementou seu contador de reinício e os contadores dos dois backends; sem nenhum comando manual, o jogo persistido voltou a responder `Correct`. Os dois testes unitários originais também passaram. Um clone isolado do commit local foi construído do zero, iniciado na porta 8081, testado com um jogo completo e removido ao final.

As evidências detalhadas da auditoria foram mantidas como relatório local de validação e não integram a entrega pública, evitando arquivos acadêmicos redundantes no repositório.
