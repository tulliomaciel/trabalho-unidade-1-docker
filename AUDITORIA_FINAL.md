# Auditoria final

Data da execução: 30/11/2026. Ambiente: Windows, Docker Engine 29.6.1 e Docker Compose 5.1.4.

## Matriz de requisitos

| Requisito | Implementação | Evidência executada | Resultado |
|---|---|---|---|
| Backend Flask em Python 3.12 | `Dockerfile.backend`, imagem-base `python:3.12.7-slim` | Build concluído; `backend1` e `backend2` saudáveis | Atendido |
| Frontend React e NGINX | `frontend/Dockerfile` multi-stage com Node 18.20.4 e NGINX 1.27.3 | Página, bundle JS e navegação responderam; fluxo visual terminou em `Result: Correct` | Atendido |
| PostgreSQL | Serviço `postgres:16.6-alpine` na rede interna | Criação e leitura de jogo real confirmadas por API e `psql` | Atendido |
| Volume persistente | Volume nomeado `guess-game-postgres-data` | Jogo `RSXlh1K8` permaneceu após `docker compose down` e nova subida | Atendido |
| Múltiplos backends | Serviços `backend1` e `backend2` usando a mesma imagem | Ambos ficaram saudáveis e atenderam requisições | Atendido |
| Balanceamento real | Upstream NGINX round robin com dois servidores e DNS dinâmico | Logs alternaram entre `172.19.0.3:5000` e `172.19.0.4:5000` | Atendido |
| Tolerância à falha de backend | `restart: unless-stopped`, `init: true` e retry do NGINX | Reinícios do backend passaram de 0 para 1; 20/20 healthchecks responderam durante a falha | Atendido |
| Reinício dos demais serviços | Mesma política em NGINX e PostgreSQL | Contadores de reinício de ambos passaram de 0 para 1; retornaram saudáveis | Atendido |
| Redes | Redes `frontend` e `backend`; banco sem porta publicada | `docker compose ps` mostrou somente a porta 8080 publicada | Atendido |
| Atualização independente | Tags e imagens-base parametrizadas por variáveis | `docker compose config --images` refletiu versões independentes para os três componentes | Atendido |
| Node 18 e Python 3.12 | Tags explícitas nos Dockerfiles | Builds usaram Node 18.20.4 e Python 3.12.7 | Atendido |
| Preservação da aplicação | Mudanças limitadas à infraestrutura, documentação e `.gitignore` | SHA-256 contra o commit original não encontrou diferenças em fontes, dependências ou testes | Atendido |
| Testes originais | `tests/test_app.py` preservado | `2 passed in 0.70s` em container descartável | Atendido |
| URL informada | Porta configurável com padrão 8080 | `http://localhost:8080` respondeu HTTP 200 | Atendido |
| Documentação | `README.md` | Arquitetura, execução, manutenção, testes e atualização documentados | Atendido |
| Reprodução limpa | Clone isolado do commit `2d9497d` | Build, HTTP 200 e jogo `Correct` na porta 8081 | Atendido |

## Testes realizados

1. `docker compose config --quiet`: aprovado.
2. `docker compose build --pull`: backend e frontend construídos; o React compilou com sucesso.
3. `docker compose up -d`: quatro serviços iniciados e saudáveis.
4. Frontend: HTML HTTP 200, elemento React presente e bundle `/static/js/main.15c5507e.js` HTTP 200.
5. Jogo via API: criação, tentativa incorreta e tentativa correta (`Correct`).
6. Jogo via navegador: criação pela página Maker e tentativa correta pela página Breaker.
7. Banco: registro criado confirmado diretamente com `psql`.
8. Balanceamento: dez chamadas sucessivas alternaram entre os dois endereços upstream.
9. Resiliência: falhas reais dos processos Flask, NGINX e PostgreSQL incrementaram seus contadores de reinício.
10. Persistência: o mesmo jogo continuou disponível após remover e recriar containers e redes, sem remover o volume.
11. Testes unitários originais: 2 aprovados.
12. Auditoria dos fontes: somente `.gitignore` e `README.md` diferem entre os arquivos originais rastreados.
13. Reprodução limpa: clone isolado do commit local, build completo e fluxo de jogo aprovado; stack e volume temporários removidos ao final.

## Limitações observadas

- Há uma única instância PostgreSQL; reinício automático não equivale a alta disponibilidade.
- O repositório PostgreSQL original mantém uma conexão persistente. Após uma queda real do banco, o banco reinicia e preserva os dados, mas os backends precisam ser reiniciados para renovar suas conexões.
- O backend usa o servidor de desenvolvimento do Flask porque incluir outro servidor WSGI exigiria alterar as dependências originais, o que contrariaria a restrição do trabalho.
- O `npm ci` reporta vulnerabilidades em dependências do Create React App original. Elas não foram atualizadas para evitar mudanças no código e nas dependências fornecidas.
- A publicação no GitHub depende de autenticação disponível na máquina e é auditada separadamente do funcionamento local.
