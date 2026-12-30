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

## Passagens entre telas na versão 0.2.8, build 11

A suíte em uma cópia temporária do projeto registrou 918 testes, com 916 aprovações, dois testes de importação pulados e nenhuma falha. Os seis casos de `PassageTests` cobrem geometria, projeção, pressão continuada, troca de gesto, limites manuais, restauração e memória por conjunto de telas.

Na versão assinada instalada, um processo separado enviou eventos de mouse com CGEvent. O processo de teste não executou o controlador de passagens. As coordenadas abaixo são pontos globais com origem no canto superior esquerdo da tela principal.

| Borda de saída | Ponto bloqueado | Chegada observada |
| --- | --- | --- |
| Inferior do ultrawide | (2476, -1) | Tela interna (1088, 6) |
| Esquerda do ultrawide | (0, -1174) | HDMI (-6, -708) |
| Esquerda da tela interna | (0, 577) | HDMI (-6, -273) |

Em cada percurso, o primeiro contato manteve o ponteiro na borda. Um segundo movimento de 12 pontos para fora acionou a passagem. Durante o arraste pela barra de título, uma janela de teste de 480 × 260 passou do ultrawide para a tela interna. A origem da janela era (884, 243) antes e depois de soltar o botão.

O ensaio usou deslocamentos simulados na borda. A sensibilidade com mouse físico e trackpad e a reconexão física dos monitores ainda precisam de validação manual.

## Movimento contínuo na versão 0.2.9, build 12

A suíte registrou 923 testes, com 921 aprovações, dois testes de importação pulados e nenhuma falha. Os novos casos verificam a conversão nos dois sentidos, o deslocamento em milímetros, a recuperação de ajustes por conjunto de monitores, o arraste e o descarte de eventos antigos.

Testei a versão instalada com CGEvent em processo separado, usando os tamanhos informados pelo sistema, os centros dos dois monitores externos alinhados e a tela interna centralizada abaixo do ultrawide. Mantive a disposição original do macOS.

| Percurso | Resultado em pontos globais |
| --- | --- |
| Ultrawide → HDMI → ultrawide pelo centro | Y de −720 para −368 e de volta a −720 |
| Ultrawide → HDMI → ultrawide a um quarto da altura | Y de −1080 para −608 e de volta a −1080 |
| Tela interna → ultrawide → tela interna pelo centro | X de 756 para 1720 e de volta a 756 |
| Ultrawide → tela interna fora do alinhamento físico | A regra de borda bloqueada levou o ponteiro de (2580, −1) a (1134, 6) |
| Arraste pela barra de título até a tela interna | Origem da janela de 480 × 260 em (506, 243) antes e depois de soltar |

O teste compara as coordenadas observadas com a geometria configurada. O alinhamento visual depende da posição real dos painéis e da precisão das diagonais, especialmente com adaptadores HDMI.

## Latência das passagens na versão 0.2.10, build 13

Na execução completa, 924 dos 926 testes passaram e dois foram pulados. A suíte exercita cem inversões de direção em intervalos simulados de 1 ms enquanto a consulta ao Dock está pendente. Também verifica o arraste, a tecla Option, a pausa do recurso e a passagem em bordas bloqueadas com movimento contínuo.

Comparei os dois binários assinados no mesmo Mac. Um processo separado alternou dez vezes entre o ultrawide e o HDMI. O cronômetro começa ao postar o movimento com CGEvent e termina quando a consulta ao ponteiro retorna a posição de destino. A resolução inclui o intervalo de consulta e o agendamento do processo de teste.

| Versão | Mediana | Mínimo | Máximo |
| --- | --- | --- | --- |
| 0.2.9 | 4,34 ms | 1,91 ms | 7,72 ms |
| 0.2.10 | 0,71 ms | 0,43 ms | 1,26 ms |

Uma amostra seguinte ao cruzamento levou 6,31 ms na versão 0.2.10. O ensaio mede a atualização das coordenadas. A latência do mouse físico e a apresentação de quadros nos monitores não foram medidas. Com acesso limitado a aplicativos específicos, o Windows usa o monitor passivo e esses tempos podem variar.

## Alinhar monitores na versão 0.2.11, build 14

A suíte registrou 929 testes, com 927 aprovações, dois casos de importação pulados e nenhuma falha. Os testes novos cobrem o alinhamento de telas lado a lado e empilhadas, a recuperação de um alinhamento sem faixa comum, a projeção da guia física nos dois painéis e a passagem pelo canto inferior do ultrawide.

O ensaio local com o componente de alinhamento exibiu a linha no HDMI e no ultrawide a 20%, 50% e 80% da faixa compartilhada. Os dois painéis de teste apareceram nas coordenadas esperadas, ignoraram cliques, não tomaram o foco e sumiram ao desativar a guia. Conferi a interface em português e inglês.

Após instalar o pacote assinado, reli a calibração local de 32 polegadas com as bases alinhadas. A simulação de ida e volta em três alturas recuperou as posições de saída com erro inferior a um ponto. O alinhamento visual final depende da posição dos painéis na mesa.

## Guia para três telas na versão 0.2.12, build 15

A suíte registrou 932 testes, com 930 aprovações, dois testes de importação pulados e nenhuma falha. As novas verificações cobrem o sentido do controle da linha amarela, a escolha do monitor acima de cada parte da tela interna, o retorno pelos dois monitores superiores e a preservação das bordas fora da região compartilhada.

Com os ajustes locais, simulei quatro percursos de ida e volta do MacBook, incluindo dois pontos próximos à divisão. Repeti com eventos de arraste sem postar movimentos no sistema. As oito trajetórias retornaram à posição horizontal original com erro inferior a um ponto. Conferi a troca entre duas e três guias e os controles de avançar e voltar na versão instalada. A posição física da divisão precisa ser conferida olhando a mesa.

## Disposição das telas no macOS na versão 0.2.13, build 16

A suíte registrou 935 testes, com 933 aprovações, dois casos pulados e nenhuma falha. Os testes novos verificam o arraste das três telas nos dois eixos, a preservação da tela principal e das resoluções, a divisão calibrada, a recusa de sobreposições, telas isoladas e identificadores duplicados.

No Mac com três telas, o botão **MacBook sob a divisão** aplicou a prévia no macOS. Um processo separado observou as posições de cada monitor pelo Core Graphics e confirmou a restauração automática nas duas tentativas, em 15,25 e 15,39 segundos. A opção de salvar permanentemente ficou fora do ensaio.

Com o app instalado, enviei movimentos de ponteiro por CGEvent em 11 posições do MacBook na disposição inicial e nas mesmas 11 durante a prévia. Na calibração usada no ensaio, a posição horizontal 1174 levou ao HDMI e a 1175 ao ultrawide. A volta usou a posição horizontal medida na chegada. Nos dois cenários o ponteiro acertou o monitor e voltou ao mesmo pixel em todos os percursos. O erro máximo absoluto foi inferior a 0,000054 ponto. O teste mede as coordenadas registradas pelo sistema. A conferência do alinhamento físico dos painéis depende da posição deles na mesa.

## Travessia lateral na versão 0.2.14, build 17

Na versão 0.2.13, simulei a saída do ultrawide pela linha azul a 720 pontos do topo. Na passagem lenta com deslocamento horizontal informado como zero e na passagem após uma pausa de 310 ms junto à borda, o ponteiro chegou ao HDMI a 360 pontos do topo. O centro da guia amarela estava a cerca de 627 pontos.

Na versão 0.2.14 instalada, comparei as posições retornadas pelo sistema com os retângulos das duas guias visíveis. Quatro idas e quatro voltas com CGEvent acertaram as linhas, incluindo os dois casos acima. A chegada ao HDMI ficou a 626,75 pontos do topo e a volta ao ultrawide ficou a 720. O ensaio parou ao detectar movimento externo. Os resultados se referem a eventos simulados.

A suíte executou 938 testes, com 936 aprovações, dois casos pulados e nenhuma falha. Há cobertura de movimentos curtos, pausas junto à borda, arraste, eventos ainda referenciados à posição anterior, inversão de direção e saltos sem relação com a travessia.

## Movimento físico e edição do mapa na versão 0.2.15, build 18

Na versão anterior, em vinte passagens físicas do ultrawide para o HDMI, a posição corrigida voltava à altura nativa do macOS após o cruzamento. O ensaio com eventos sintetizados não reproduzia essa volta. A nova versão reposicionou o cursor do sistema. O problema mudou de comportamento, mas o uso físico continuou desconfortável, com pausas e saltos.

A suíte executou 942 testes, com 940 aprovações e dois casos pulados. Os novos casos cobrem a sincronização do cursor, falha ao reposicioná-lo, movimentos consecutivos de monitores em um rascunho e retorno à posição original.

## Continuidade após a travessia nas versões 0.2.16 e 0.2.17

A versão 0.2.16 voltou a associar o movimento físico ao cursor imediatamente após o reposicionamento, seguindo a [implementação do SDL para macOS](https://github.com/libsdl-org/SDL/blob/main/src/video/cocoa/SDL_cocoamouse.m#L550-L558). A medição com o mouse físico revelou uma segunda falha. Quando o deslocamento do evento seguinte incluía o salto entre as telas, o Windows podia aplicar o ajuste novamente. Uma reprodução por CGEvent nessa versão instalada registrou um deslocamento adicional de 197,85 pontos.

Na 0.2.17, build 20, a compensação de eventos em trânsito exige que a posição ainda esteja perto da trajetória anterior. O teste de regressão falhou com o código anterior e passou com a correção. A suíte executou 945 testes, com 943 aprovações, dois casos pulados e nenhuma falha.

- Em quatro travessias físicas entre o HDMI e o ultrawide, a primeira continuação de mais de dois pontos apareceu entre 5 e 10 ms depois da chegada. Não se repetiu o deslocamento inicial. Esse intervalo mede a posição do ponteiro no sistema, sem medir a atualização dos painéis.
- Com CGEvent na versão instalada, cinco percursos completos de ida e volta tiveram deslocamento adicional inferior a 0,002 ponto na continuação e diferença de até dois pontos na volta. O ensaio parou na sexta altura ao detectar uma posição inesperada. A disposição e a calibração haviam mudado entre as versões.
- Sem injetar movimentos no sistema, a simulação com oito alturas nos dois sentidos, com ponteiro livre e arraste, acertou as 32 passagens. A avaliação visual do usuário confirmou a melhora.

## Passagem em segundo plano na versão 0.2.18, build 21

Com o Windows 0.2.17 em segundo plano, observei uma passagem física seguida de 466 ms até o próximo deslocamento acima de dois pontos. A amostra isolada não permite distinguir uma pausa da mão de uma interrupção do sistema. A [documentação da Apple sobre a associação do cursor](https://developer.apple.com/documentation/coregraphics/cgassociatemouseandmousecursorposition%28_%3A%29) descreve o uso em primeiro plano. A versão 0.2.18 usa uma fonte de eventos com intervalo de supressão zero para movimentos livres em segundo plano. O caminho anterior continua ativo durante arrastes e em primeiro plano.

A suíte executou 947 testes, com 945 aprovações e dois casos pulados. Com o app instalado, sem janela aberta e em segundo plano, o ensaio com CGEvent fez oito idas e voltas em alturas diferentes e mais sete em sequência rápida, uma delas após uma pausa de 360 ms junto à borda. As 30 travessias preservaram a altura calculada com erro abaixo de 0,001 ponto, sem deslocamento adicional na amostra seguinte. O maior tempo observado até a coordenada de chegada foi de 4,5 ms. Esses tempos são de eventos simulados. A resposta do mouse físico com o mapa fechado ainda precisa de confirmação.
