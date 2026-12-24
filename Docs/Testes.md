# Validação do Windows para macOS

Todos os itens da tabela usam macOS 27.2.1 (26B131), Apple Silicon arm64, Xcode 27.3 (27C47), compilador Swift 6.4.4 e Windows 0.1.0 build 1, revisão de código `03121a68bc2b46a483c1bfa73457e2c60a12672a`. Havia uma tela interna Retina e duas externas, uma 1920 × 1080 e uma 3440 × 1440. Nenhum cabo foi removido. Não houve modificação das proteções, login, logout ou repouso forçado.

## Suíte e pacote

|Execução|Esperado|Observado|Resultado|
|---|---|---|---|
|Base 2.0.7, main 79a922da41a8ecb19c5844591e19cdd90a9fb67c, Debug|Compilar e executar suíte intacta|858 testes, 856 aprovados, dois pulados, zero falhas|Passou|
|P0, d3e8bb3|Base mais nove casos|867 registrados, dois pulados, zero falhas|Passou|
|P1, árvore consolidada em ecc6f86|Acrescentar zonas e preenchimento|869 registrados, dois pulados, zero falhas|Passou|
|Final Debug, 03121a6|Preservar suíte e validar adicionais|874 registrados, 872 aprovados, dois pulados, zero falhas em 9,397 s. Foram adicionados 16 testes. Dois asserts herdados de identidade passaram a exigir os identificadores do fork.|Passou|
|Release universal|Validar Mach-O e assinatura ad hoc|arm64 e x86_64, macOS 14.0 mínimo, sem Sparkle. ZIP extraído em diretório temporário e aprovado por codesign --deep --strict. Abrir no ARM64 manteve o processo vivo por 4,5 s sem erro fatal, depois o processo de teste foi encerrado.|Passou|
|Release Intel|Executar em Mac Intel|Sem equipamento Intel|Não executado|
|CLI|Listar três perfis e rejeitar UUID inválido|Arquivo de exemplo em HOME temporário retornou os três nomes e UUIDs. Entrada inválida terminou com código 64.|Passou|

A base marca testImportClearsInvalidActiveShortcut e testImportClearsOmittedActiveShortcut como instáveis e pulados. Os dois seguem pulados. O serviço com.apple.linkd.autoShortcut emitiu mensagens de conexão já na base. A primeira compilação teve uma referência de projeto inválida durante a remoção de Sparkle e houve erros de tipagem Swift durante o desenvolvimento. Corrigidos antes da suíte final. A verificação estrita em Documents encontrou FinderInfo inserido por File Provider. Scripts/verify.sh extrai e verifica o ZIP num diretório temporário local, sem alterar a assinatura ou as políticas do sistema.

## Cenários solicitados

A coluna de resultado avalia o cenário físico completo. Os ensaios de escopo menor estão identificados separadamente. Os testes de janela real criam NSWindows temporárias sem dados do usuário, não inspecionam imagens da tela e as fecham ao final. AXIsProcessTrusted retornou false no host de testes. O ensaio AppKit usa escrita local de NSWindow. Ele não demonstra autorização ou latência de AX entre processos.

|Nº|Esperado|Observado|Resultado|
|---|---|---|---|
|1a|Cinco janelas reais em duas telas, mover todas, restaurar medidas e posições|Cinco NSWindows em duas das três telas reais, ordem invertida e títulos iguais. Todas voltaram pelo plano e executor com escrita direta AppKit. 2,077 ms do planejamento à leitura final de frames.|Passou|
|1b|Repetir manualmente com AX em apps de teste externos|Permissão AX ausente. Movimentação do ensaio 1a foi programática.|Não executado|
|2|Mesmo título e ordem invertida sem duplicação|Afinidade e alocação verificadas em cinco janelas reais do mesmo processo e em inventário sintético de dois apps. Identidade após relançar apps externos não comprovada.|Passou no AppKit|
|3|Desconectar, trabalhar no notebook, reconectar e preservar posições|Somente troca de topologia sintética. Falta operação física.|Não executado|
|4|Dez ciclos físicos sem perda|Dez ciclos de inventário simulado, JSON e executor injetado passaram, com cinco movimentos no retorno e zero escritas no replay. Nenhum ciclo físico.|Não executado|
|5|Uma, duas e três telas, trocar principal e girar uma|Inventário do Mac com três telas e editor real testados. Uma e duas telas ativas, rotação e troca de principal somente simuladas.|Não executado|
|6|Repouso, despertar, login e reinício com memória|Reabertura do repositório e nova instância em teste passaram. Sem ciclo de sessão real.|Não executado|
|7|App ausente ou lento, modal, fullscreen, mínimos e revogação|Ausência, tamanho divergente, falha e cancelamento simulados. Processo real iniciado sem autorização. A revogação em uso e casos AX externos ficaram pendentes.|Não executado|
|8|Alterar escala, Dock e monitor durante execução|Testes geométricos e cancelamento por geração passaram. Ajustes reais preservados.|Não executado|
|9|Setas, composição, conflito e reversão via teclado|Máquina de estados e suíte de atalhos passaram. Sem captura real de teclas globais.|Não executado|
|10|Editar ⅔ + ⅓ e aplicar por três entradas|Grades e UUIDs testados em código. O fluxo físico de menu, atalho e arraste ficou pendente.|Não executado|
|11|Gesto, Esc, alvo e preservação de cliques|Direções simuladas passaram. Sem dispositivo exercitado no app autorizado.|Não executado|
|12|Preencher, ajustar vizinhas, agrupar e desfazer|FreeSpace, grades, pilhas e testes de ajuste cooperativo passaram. Falta ciclo AX.|Não executado|
|13|Três abas, desligar tela e recuperar após falha|Sem ensaio físico de gavetas.|Não executado|
|14|Painel e reserva em mudança de tela|Suíte de Todo Mode passou. Sem validação do painel contra terceiro.|Não executado|
|15|Importar, migrar, rejeitar inválido, reiniciar e sincronizar|JSON legado, arquivo inválido sem perda, reabertura, exemplos e remoção de dados da cópia portátil passaram. Diálogos de importação e iCloud entre dois Macs não exercitados.|Não executado|
|16|Medir comando, recursos e estabilização|Medições locais abaixo. Não foi medida a latência física de reconexão. A meta de três segundos continua em aberto.|Não executado|

### Medidas da execução final

O teste testPlanningCost usa 21 amostras em Debug de planejamento e execução sem escritas com frames já posicionados. testSimulatedIdleSamples retém o inventário, o plano e as regras, aguarda 350 ms por tamanho e mede tempo de CPU do processo e pico cumulativo de RSS por getrusage. O host inclui XCTest, AppKit e a suíte anterior. O pico compartilhado não mede a alocação incremental de cada inventário.

|Janelas simuladas|Mediana em ms|P95 em ms|CPU do host durante pausa|Pico RSS do host|
|---:|---:|---:|---:|---:|
|5|0,058|0,069|1,79%|184.025.088 bytes|
|20|0,359|0,371|2,58%|184.025.088 bytes|
|100|2,341|5,475|1,90%|184.025.088 bytes|

No teste separado do Release sem acesso a outros apps, três amostras por ps, espaçadas 1,5 s, deram 1,9%, 0,1% e 0,0% de CPU e 80.880 KiB de RSS. A janela de autorização faz verificação periódica até receber acesso. Amostras curtas não caracterizam consumo prolongado com automação ativada. Os 850 ms de espera configurada para estabilização não são medida de reconexão.

## Roteiro físico pendente

Use apenas janelas descartáveis. Encerre os demais gerenciadores temporariamente, autorize uma cópia estável do Windows e salve um perfil manual de segurança. Organize cinco janelas, duas com mesmo título, marque memória e deixe os perfis intencionais em modo manual. Aguarde a gravação, desconecte, reorganize no notebook e reconecte. Registre em cada retorno a hora de estabilização da área útil, a hora do último frame correto, os resultados da aba Resultados e a possibilidade de desfazer. Repita dez vezes e depois com perfis vinculados. Teste uma mudança durante a aplicação e um arraste em curso. Não use sessões de trabalho sensíveis para testar falha, repouso ou revogação.

SHA-256 de Windows-0.1.0-universal.zip

`de51ebc8fc2b0529404c6af1a3ca8e128452577c0e196a129af5ab1cea814ec3`

## Divisória compartilhada · 0.1.1

Código de referência `b4cec0b`. macOS 27.2.1 em Apple Silicon, Xcode 27.3. Os testes em `SharedDividerTests` controlam a geometria de entrada. Três usam janelas AppKit ocultas no próprio processo e simulam o acesso aos frames. Nenhum deles envia arrastes de mouse a outros aplicativos.

| Cenário | Esperado | Resultado |
| --- | --- | --- |
| Arraste pelos dois lados, inclusive com origem de tela negativa | Conservar os limites externos e voltar à divisão inicial sem acumular erro | Passou. Largura total de 1.920 pt e folga de 1 pt preservadas nos casos correspondentes |
| Duas janelas empilhadas | Preservar o topo e a base e respeitar a altura mínima | Passou. A janela inferior ficou com 260 pt e a superior com 790 pt |
| Aplicativo que não informa a largura mínima | Corrigir a divisão ao soltar a borda | Passou. O par terminou com 1.240 pt e 680 pt |
| Borda coberta, janelas em telas diferentes, canto, movimento ou cancelamento | Ignorar o par ou o gesto sem mexer na vizinha | Passou nos casos simulados |
| Arrastar a borda entre dois aplicativos externos por Acessibilidade | Conferir o movimento contínuo e os limites reais de cada aplicativo | Não executado nesta suíte |

A primeira execução da suíte com os oito testes novos teve três falhas de asserção em dois testes preexistentes de cancelamento de animação. A repetição sem recompilar e com execução serial passou com 882 testes, dois pulados e zero falhas. Os oito testes da divisória passaram nas duas execuções.
