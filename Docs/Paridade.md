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
