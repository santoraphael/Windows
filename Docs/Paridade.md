# Auditoria anterior ao desenvolvimento

Rectangle 2.0.7 build 114, main em 79a922da41a8ecb19c5844591e19cdd90a9fb67c. A tag v2.0.7 está um commit atrás, a diferença é o número da versão no projeto. [Releases](https://github.com/rxhanson/Rectangle/releases), README, TerminalCommands e scheme conferidos. Projeto declara 10.15 mas ambos os targets usam RECOMMENDED_MACOSX_DEPLOYMENT_TARGET, resolvido em 14.0 no Xcode 27.3, também mínimo do README. Swift 5 no compilador 6.4.4. Em macOS 27.2.1 arm64, build-for-testing e test-without-building com CODE_SIGN_IDENTITY=- no scheme Rectangle concluíram com 858 testes, 2 pulados e nenhuma falha. Avisos de conexão ao serviço autoShortcut não interromperam XCTest.

O scheme hospeda XCTest no app Debug. Os grupos sincronizados do Xcode incluem novas fontes. AppDelegate aguarda AccessibilityAuthorization, registra ShortcutManager (MASShortcut), SnappingManager, WindowManager e observadores. WindowAction envia ExecutionParameters por notificação. WindowCalculationFactory calcula em AppKit e AccessibilityElement escreve em AX. ScreenDetection usa área corrigida com Dock, Stage, Todo, notch e gaps. As abas de SettingsWindowController hospedam SwiftUI. Defaults e Config usam UserDefaults e JSON. Atenção a Sparkle, suporte compartilhado no Config, escrita automática em MacTilingDefaults e URLs do original.

|Capacidade|Base|Evidência em Rectangle|Teste em RectangleTests|Extensão e aceite|Prioridade|
|---|---|---|---|---|---|
|Snap, metades a dezesseis avos, terços verticais e repetição|Completa|WindowAction, WindowCalculation, SnapAreaModel|SnappingTests, WindowCalculationTests, VerticalActionTests|Preservar catálogo e ciclos|P0|
|Próxima tela e tela numerada|Completa|DisplayTransfer, ScreenDetection|DisplayTransferTests, ScreenAndDisplayTests|Reusar, excluir destinos opcionais|P0|
|Catálogo de layouts, captura e editor|Ausente|LayoutHelperWindowCatalog só auxilia a escolha|LayoutHelperTests não cobre persistência|Capturar, editar sem mover, reabrir JSON|P0|
|Correspondência e restauração|Parcial|AccessibilityElement, WindowUtil, ImmediateWindowPlacement|WindowSizeConstraintTests|Cinco slots sem reutilizar janelas e ignorar equivalentes|P0|
|Perfis e memória de topologia|Ausente|TodoDisplayChangeReflow só atende Todo|TodoModeTests|Retorno físico sem contaminar mapa anterior|P0|
|Gatilhos e histórico|Parcial|NewWindowActionManager, WindowHistory, ReverseAllManager|NewWindowActionTests|Cancelar plano obsoleto e desfazer lote|P0|
|Setas compostas|Parcial|ShortcutManager, RepeatedExecutionsCalculation|ShortcutTests|Direita e acima formam quadrante na mesma janela|P0|
|Zonas e ações personalizadas|Parcial|SpecifiedCalculation, SnapEdgeDetection|SnappingTests|Arrastar no interior e aplicar por UUID|P1|
|Gestos direcionais e menu rápido|Ausente|MouseButtonShortcut trata botões|ShortcutTests|Soltar aplica, Esc cancela|P1|
|Grade, linhas, colunas, cascata, pilhas e app ativo|Completa|MultiWindowManager, StackCycleManager|GridTilingTests, BandTilingTests, StackAndOverlapTests|Manter e acrescentar grupos assimétricos|P1|
|Preenchimento e vizinhas|Parcial|SnappedWindowFit, CooperativeCornerResize|SnappedWindowFitTests, CooperativeResizeTests|Área sem sobreposição e reversão|P1|
|Gavetas|Ausente|Sem gerenciador|Nenhum|Recuperar sem deixar janela fora da tela|P2|
|Painel lateral|Parcial|TodoManager já tem lado, unidade, atalhos e reflow|TodoModeTests|Fixar destino e limitar reserva|P2|
|Configuração, menu, URL e login|Parcial|Config, AppDelegate, LaunchOnLogin|DefaultsAndConfigTests, JSONDefaultTests|Prévia, backup, UUID, opt-in|P2|
|iCloud|Ausente|Entitlements vazios|Nenhum|Seleção, conflito e cópia local|P2|

## Sequência

1. Isolar nome, preferências, ícone, atualização e alterações de sistema.
2. Construir tipos, repositório, planejamento puro e testes. Integrar AX, eventos, editor, menu e atalhos. Compilar e testar P0.
3. Estender ações com zonas, gestos e grupos. Verificar novamente.
4. Implementar recuperação, painel e automação, verificar pacote universal e registrar as lacunas de validação física.

Referências funcionais públicas consultadas sem uso de binários comerciais ou de suas imagens e textos. [Comparação](https://rectangleapp.com/comparison), [visão geral](https://rectangleapp.com/pro/), [layouts](https://rectangleapp.com/pro/docs/layouts/), [ações](https://rectangleapp.com/pro/docs/custom-size-position/), [teclas](https://rectangleapp.com/pro/docs/keyboard-shortcuts/), [cursor](https://rectangleapp.com/pro/docs/cursor-movement/), [gesto rápido](https://rectangleapp.com/pro/docs/quick-throw/), [gavetas](https://rectangleapp.com/pro/docs/stash/), [comportamento](https://rectangleapp.com/pro/docs/behavior/).

## Entrega do Windows 0.1.0

A tabela inicial descreve a base. Abaixo, “implementado” indica código executável verificado por compilação e pelos testes indicados. A aprovação física é independente e está em [Testes](Testes.md). A revisão da aplicação é `03121a68bc2b46a483c1bfa73457e2c60a12672a`. Commits posteriores atualizam documentação e empacotamento.

|Área|Situação no fork|Arquivos sob Rectangle/Workspace e integração|Testes e ressalvas|
|---|---|---|---|
|P0 · Biblioteca e captura|Implementado|LayoutModel, LayoutRepository, WindowInventory, WorkspaceView, WorkspaceCommands|testPersistence, testExampleAndPrivacy, testMigrationAndBrokenData. Por padrão sem títulos, PID e número da janela. Não captura estado de documentos.|
|P0 · Editor proporcional|Implementado em parte|MonitorCanvas, ProfileSettings e SettingsWindowController|testGeometry e testRealTopologyAndSettings. Prévia de medidas em telas atuais. Sem simulador de uma tela física ausente. Ícones selecionáveis do catálogo SF Symbols. O mínimo só é conhecido quando o app informa.|
|P0 · Correspondência|Implementado|LayoutPlanner em LayoutModel e inventário AX|testFiveEqualTitlesAndMissing, testWildcardAndRegex. A similaridade exige interseção de pelo menos ⅔ das palavras distintas. Sem sessão anterior e sem título, posição, ordem e desempate estável na sessão são heurísticas.|
|P0 · Aplicação, erros e desfazer|Implementado em parte|LayoutExecutor em LayoutRepository, LayoutCoordinator, AccessibilityElement.setImmediateFrame|testPartialFailureAndCancellation, testTemporaryAppKitWindows. O lote usa fila serial e verifica o frame retornado. Minimizada, oculta, inacessível ou ausente fica sem correspondente. Não restaura uma sessão de navegador. Desfazer depende da mesma sessão.|
|P0 · Topologia, memória e gatilhos|Implementado, pendente confirmação física|ScreenTopologyService e WindowEvents em WindowInventory, LayoutCoordinator|testTenReturnsAndPriority, testTenSimulatedRoundTripsNoWritesOnReplay. CoreGraphics invalida gerações e AppKit compara áreas úteis. Não há identificação física infalível sem série confiável.|
|P0 · Setas, troca e passos|Implementado|ArrowMachine em LayoutRepository, WorkspaceCommands e WorkspaceActions, ShortcutManager e MASShortcut existentes|testArrowTransitions e ShortcutTests. O sistema pode reservar combinações. A verificação de conflitos é feita durante o registro.|
|P1 · Zonas e ações|Implementado em parte|WorkspaceTools, SlotEditor, SnappingManager e DirectionalGesture|testDirectionsAndGrid. Compartilham UUID e suportam sequência. A ordem de conflito é a ordem da lista. Definição geométrica com uma unidade por retângulo. Arrastar depende de ⇧ e snap ativo.|
|P1 · Gestos e painel rápido|Implementado em parte|DirectionalGesture, WorkspaceCommands e PassiveEventMonitor existente|Setores testados. Menu NSMenu perto do cursor. O gesto de movimento livre usa prévia e posiciona ao soltar. Limiar mínimo e longo configuráveis, tolerância de 3 pt, botão central opcional. Sem multitoque bruto, remapeador ou localização fixa do painel.|
|P1 · Grupos e preenchimento|Implementado em parte|WorkspaceActions, MultiWindowManager, SnappedWindowFit, CooperativeCornerResize|testFreeSpaceAndUnavailable e testes de grade, pilha e resize da base. Reflow opcional de par/trio ao minimizar ou fechar. O ajuste cooperativo herdado não resolve todas as adjacências arbitrárias.|
|P2 · Gavetas|Implementado em parte|DrawerManager e AppDelegate.applicationWillTerminate|Usa minimização, abas, passagem do cursor e diário conservador. Não há animação própria ou garantia de recuperar janelas ambíguas. Recuperação real não executada.|
|P2 · Painel|Implementado para um painel|TodoManager, ScreenDetection, WorkspaceTools|TodoModeTests da base. Seleção de monitor e limite de reserva de 75%. Exclui da automação o app reservado. Múltiplos painéis simultâneos não oferecidos.|
|P2 · Preferências e automação|Implementado em parte|Automation, WorkspaceTools, Config, AppDelegate, Scripts/windows|testMigrationAndBrokenData, DefaultsAndConfigTests e teste do list. Menus editáveis. Configuração herdada e layouts em arquivos independentes. Nem todos os ajustes adicionais viajam no JSON.|
|P2 · Transferência opcional|Parcial|Automation, Desk.portable|testExampleAndPrivacy. Pasta selecionada, seleção explícita, backups e confirmação. Não há replicação contínua, coordenação de edições simultâneas, CloudKit ou entitlement de ubiquidade provisionado.|
|Qualidade e distribuição|Parcial|AppIcon.icon, Info.plist, projeto Xcode e Scripts/build.sh|Pacote universal verificado e executado no ARM64. Sem instalação ou publicação. Interface nova em português e inglês com alguns termos técnicos. VoiceOver, aparência, atalho físico e execução Intel precisam de conferência.|

### Decisões de implementação

O AppDelegate compõe os controladores. Os nomes do módulo e do scheme preservam o histórico. O caminho de produção é local.janelinhas.windows. O perfil fica em um Desk com regras Slot e FrameSpec. As coordenadas são lógicas com origem no canto superior esquerdo da tela principal. Reutilizamos a conversão screenFlipped, a área ajustada do Rectangle, os cálculos de presets, a abstração AX e o registro de atalhos da base. A aplicação de lotes não troca o motor de snap. A implementação herdada contém _AXUIElementGetWindow no bridging header. O inventário novo cruza a lista pública de janelas visíveis com AX pelo processo e frame. Alguns fluxos originais e a busca herdada sob o cursor ainda podem chamar o helper privado da base.

O gerenciador mantém em disco o último retrato estável por configuração. Ele não tenta capturar posições antigas depois da desconexão. Um evento de mudança invalida a geração da fila. O motor aguarda 850 ms de estabilização, compara novamente e aguarda o fim de um arraste. A memória é atualizada após 650 ms de silêncio de eventos AX. Uma mudança imediatamente antes da desconexão pode não ter sido consolidada. A escrita de frames é descartada ao detectar equivalência dentro de 1 pt. A segunda aplicação ainda consulta o inventário. Ações originais, gestos, menu e algumas operações das gavetas ainda fazem consultas AX no thread principal. Um aplicativo lento ou que não emita notificações pode afetar a experiência.

### Extensões independentes

Sem afirmar exclusividade em relação ao produto comercial, o fork acrescenta uma política explícita de memória por topologia separada de perfis, um diagnóstico de resultados por regra sem títulos, uma cópia portátil que desliga ações automáticas sensíveis e testes de reaplicação com cancelamento e contagem de escritas. O arquivo [Arquivos.txt](Arquivos.txt) relaciona as mudanças desde a base, inclusive as remoções de arte e configuração do atualizador.
