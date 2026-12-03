# Tucano para Apple Watch

App de relógio do [Tucano](https://github.com/eduwxyz/tucano): fale com os seus agentes pelo pulso, aprove o que eles pedem e veja quanto o time está consumindo. A voz vem primeiro; o teclado é a segunda opção.

<p>
  <img src="docs/images/mata/home.png" width="200" alt="Início: o Tuca no galho, para tocar e falar">
  <img src="docs/images/mata/today.png" width="200" alt="Hoje: tokens do dia e o gasto na API, por agente">
  <img src="docs/images/mata/pace.png" width="200" alt="Ritmo: folga das assinaturas até zerar">
  <img src="docs/images/mata/replies.png" width="200" alt="Respostas: o que os agentes mandaram">
</p>
<p>
  <img src="docs/images/mata/reply.png" width="200" alt="Ler uma resposta: a mata escurece para o texto ficar fácil de ler">
  <img src="docs/images/mata/approval.png" width="200" alt="Aprovação de risco: tempestade na mata e segurar para confirmar">
  <img src="docs/images/mata/compose.png" width="200" alt="Escrever: dite ou digite e escolha o agente">
</p>

> As telas acima vêm da prévia do visual novo (a mata), feita com o mesmo desenho do app. Cada tela é um lugar da mesma mata, na hora do relógio. Uma linha interna da lista de Respostas foi desfocada.

## O que o relógio faz

| Tela | Para quê |
|---|---|
| **Início** | Toque no Tuca (o tucano do ícone) e fale. O fundo é uma janela para a mata, com o céu na hora do relógio. O Tucano transcreve e entrega ao agente certo. Mostra quantas coisas esperam você e quem está trabalhando. |
| **Fila** | Aprovações e perguntas dos agentes, uma por vez. |
| **Aprovação** | "Pode" ou "não", por voz ou botão. Comando que pode causar dano só aprova **segurando** o botão por 2 s. |
| **Pergunta** | Responda falando ou escolhendo uma das opções. |
| **Escrever** | Dite ou digite e escolha para qual agente vai. |
| **Hoje** (arraste para cima no Início ou gire a coroa) | Tokens do dia num anel com a cor de cada agente, valor equivalente na API, comparação com ontem no mesmo horário e os 3 agentes que mais gastaram. |
| **Ritmo** (arraste mais uma vez) | Soma do ritmo das assinaturas Claude: folga ou acima do ritmo, qual conta zera primeiro e um anel por conta. |

Também tem: notificações push com "Aprovar" e "Recusar", complicação no mostrador (`TucanoWatchWidgets`) com o número de pendências, e visual animado (o Tuca, a mata que segue a hora do dia, a aurora e os avatares dos agentes).

## O que o servidor precisa

O relógio não fala com o Tucano oficial. Ele precisa da API do relógio, que está no fork:

- **Repositório:** [eialanjones/tucano](https://github.com/eialanjones/tucano), branch [`feat/watch-api`](https://github.com/eialanjones/tucano/tree/feat/watch-api)
- **Commits do relógio:** `16dc94c6` (API, pareamento, push), `6e71eea0`, `fd5a0a36` (endurecimento) e `ee8cca77` (consumo: Hoje e Ritmo)
- **Modo:** o Tucano rodando como **servidor** (web), atrás de **HTTPS** com domínio próprio. O relógio só aceita `https://`.

### Variáveis de ambiente

| Variável | Obrigatória? | Para quê |
|---|---|---|
| `OPENAI_API_KEY` | Recomendada | Transcrição da voz com `gpt-4o-mini-transcribe` (rápida). Sem ela, o servidor usa o whisper local do Tucano (`TUCANO_WHISPER`), que é mais lento. |
| `TUCANO_APNS_KEY_FILE` | Para push | Caminho do arquivo `.p8` da chave APNs da Apple. |
| `TUCANO_APNS_KEY_ID` | Para push | ID da chave APNs. |
| `TUCANO_APNS_TEAM_ID` | Para push | Team ID da conta Apple Developer. |
| `TUCANO_APNS_TOPIC` | Não | Bundle id do app. Padrão: `io.mentorfy.tucano.watch`. Mude se usar outro bundle. |

Sem as variáveis de APNs tudo funciona, menos as notificações: o relógio só vê novidades quando o app está aberto (ele consulta a cada 20 s).

Exemplo com systemd: guarde as variáveis num arquivo só do root (ex.: `/etc/tucano/watch.env`, permissão 600) e carregue com um drop-in:

```ini
# /etc/systemd/system/tucano.service.d/watch.conf
[Service]
EnvironmentFile=/etc/tucano/watch.env
```

### Como o relógio entra (pareamento)

O relógio não tem câmera nem teclado bom, então ele mostra 6 números e a pessoa digita no Tucano:

1. No relógio, abra o Tucano. Ele chama `POST /pair/watch/start` e mostra 6 números (valem 5 minutos, uma vez).
2. No Tucano, logado: **Configurações › Pessoas › Conectar um relógio**. Digite os 6 números (`POST /pair/watch/claim`).
3. O relógio recebe a chave dele em `GET /pair/watch/poll` e passa a mandá-la como cookie `tucano=<chave>`.

A chave fica no Keychain do relógio e vale só para aquela pessoa. Para trocar de servidor, toque em **Trocar endereço** na tela de conexão.

### Rotas da API

Todas em `/api/watch/`, com o cookie do relógio:

| Rota | O que faz |
|---|---|
| `GET state` | Tudo o que a tela precisa: pendências, agentes, quem trabalha. |
| `POST hear` | Áudio WAV (até 2 MB, 20 por minuto) → texto e para qual agente vai. |
| `POST say` | `{text, agentId?}`: manda uma mensagem. |
| `POST approvals/:id` | `{decision, held}`: aprova ou recusa. |
| `POST questions/:id` | `{text}`: responde uma pergunta. |
| `POST push` | `{token, env}`: registra o aparelho para push (`production` ou `sandbox`). |
| `GET usage?tz=<minutos>` | Consumo do dia e ritmo das contas. `tz` = minutos a leste de UTC (−840 a 840). |

### Regras de segurança (do servidor, não do app)

- O relógio vê o que a pessoa já vê no Tucano: mesmas permissões, mesmos agentes. No **Hoje**, só entram os agentes visíveis para ela; o **Ritmo** mostra as contas para todos (só porcentagens e nomes, nunca chaves).
- Comando de alto risco só é aprovado com `held: true` (o botão segurado).
- Pedido de colar chave ou ligar conta **não** é aprovado pelo relógio: a tela manda fazer no iPhone ou no computador.
- Rotas recusam requisição de outra origem (`Origin` diferente). O pareamento limita tentativas por IP e a transcrição limita 20 áudios por minuto por pessoa.

## Como compilar e instalar

Precisa de Xcode 26, watchOS 26 e [XcodeGen](https://github.com/yonaskolb/XcodeGen). O `.xcodeproj` não fica no repositório: ele sai do `project.yml`.

1. Gere o projeto:

   ```bash
   xcodegen generate
   ```

2. Rode no simulador (sem assinatura):

   ```bash
   xcodebuild -project TucanoWatch.xcodeproj -scheme TucanoWatch -destination 'platform=watchOS Simulator,name=Apple Watch Ultra 4 (49mm)' -derivedDataPath build/dd CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
   ```

3. Instale num relógio real (pareado com o Mac, modo desenvolvedor ligado):

   ```bash
   xcodebuild -project TucanoWatch.xcodeproj -scheme TucanoWatch -configuration Debug -destination 'id=<UDID do relógio>' -derivedDataPath build/dev -allowProvisioningUpdates build
   ```

   ```bash
   xcrun devicectl device install app --device <UDID do relógio> build/dev/Build/Products/Debug-watchos/Tucano.app
   ```

O UDID aparece em `xcrun devicectl list devices`.

### Usando outra conta Apple

Troque no `project.yml` e gere o projeto de novo:

| Onde | Valor atual | Troque por |
|---|---|---|
| `DEVELOPMENT_TEAM` | `7ZR8T3UFXM` | O seu Team ID |
| `PRODUCT_BUNDLE_IDENTIFIER` (app e widget) | `io.mentorfy.tucano.watch` e `.widgets` | Um bundle seu |
| `com.apple.security.application-groups` (nos dois alvos) | `group.io.mentorfy.tucano.watch` | Um App Group seu |
| `AppModel.defaultServer` em `TucanoWatch/App/AppModel.swift` | `https://agents.mentorfy.io` | O endereço do seu Tucano |

No servidor, ponha o novo bundle em `TUCANO_APNS_TOPIC`. Para push em produção (TestFlight), mude `aps-environment` para `production`.

### Abrir direto numa tela (só em Debug)

Útil para capturas no simulador:

```bash
xcrun simctl launch <UDID do simulador> io.mentorfy.tucano.watch -noPushPrompt -screen today
```

`-screen` aceita `home`, `queue`, `approval`, `question`, `compose`, `today` e `pace`. `-noPushPrompt` pula o pedido de notificação.

## Onde fica cada coisa

| Pasta | Conteúdo |
|---|---|
| `TucanoWatch/App` | Estado (`AppModel`), rede (`API`), pareamento, push, Keychain |
| `TucanoWatch/Shared` | Contrato com o servidor (mesmos nomes de `src/shared/watch.ts` do fork) e formatação |
| `TucanoWatch/Screens` | Telas; `Usage/` tem Hoje e Ritmo |
| `TucanoWatch/Voice` | Gravação e envio do áudio |
| `TucanoWatch/Avatar`, `TucanoWatch/Look` | Avatares dos agentes, o Tuca, a mata, a aurora e o vidro |
| `TucanoWatchWidgets` | Complicação do mostrador |

Código em Swift 6 com concorrência estrita. Mudou o contrato no servidor? Mude `Shared/Contract.swift` ou `Shared/UsageContract.swift` junto.
