# Windows para macOS · 0.2.23

[English](README.md) · **Português do Brasil**

Organize as janelas com o teclado, salve layouts e recupere a última disposição de cada conjunto de monitores. O Windows fica na barra de menus do Mac. As configurações e os layouts são locais. [Licença MIT](LICENSE).

## Buscar janelas no Dock

No Dock, pare o ponteiro sobre o ícone de um app em segundo plano para ver suas janelas. Na **versão 0.2.23**, a galeria não abre para o app ativo e fecha quando o app ganha foco. Passe o ponteiro sobre uma miniatura para ver a versão ampliada sem restaurar a janela. Afaste o ponteiro para sair da prévia. Digite parte do título e clique na janela ou pressione Enter. A busca inclui janelas minimizadas. Esc fecha o painel. Para desativar, desmarque **Buscar janelas no Dock** no menu do Windows.

A busca usa a permissão de Acessibilidade do Dock e do app escolhido. Se o Windows já puder gravar a tela, ele também pode exibir miniaturas. Sem essa permissão, você vê ícones e títulos. Clique em **Ativar prévias** na galeria para solicitar acesso. As imagens são descartadas ao fechar o painel.

## Começar

[Baixar o Windows 0.2.23 para Mac](https://windows.hypercubelabs.xyz/Windows-0.2.23-universal.dmg) · [Ver demonstrações](https://windows.hypercubelabs.xyz/?lang=pt-BR) · [SHA-256](https://windows.hypercubelabs.xyz/Windows-0.2.23-universal.dmg.sha256)

O instalador é assinado pela Hypercube Labs e notarizado pela Apple. Requer macOS 14 ou mais recente, em Macs com Apple silicon ou Intel.

1. Abra o DMG, arraste o Windows para Aplicativos e abra **Windows.app**. O app vive na barra de menus, no ícone de quatro quadrados. Para evitar dois gerenciadores reagindo ao mesmo atalho, encerre temporariamente outros gerenciadores de janelas durante o uso do Windows. A configuração dele permanece intacta.
2. No macOS deste teste, abra **Ajustes do Sistema → Privacidade e Segurança → Controle do Dispositivo e Acesso a Dados** e autorize **Windows** a controlar janelas. Em versões anteriores, o painel se chama **Acessibilidade**. Use o botão do próprio app para chegar à seção. Se trocar a compilação assinada localmente, o macOS pode exigir nova autorização. O núcleo de layouts não precisa de gravação da tela. As miniaturas opcionais do Layout Helper herdado são um recurso separado.
3. No menu **Layouts → Editar layouts… → Monitores e atalhos**, habilite **Memorizar a última disposição de cada conjunto de telas**. Confirme **Conectar** e **Desconectar**. A memória é opcional e local. Para recuperar também ao despertar ou reiniciar o app, marque **Despertar** e **Iniciar**. Ative **Abrir ao iniciar sessão** nos ajustes gerais se desejar.
4. Com as telas conectadas, organize as janelas. Aguarde o fim do arraste e pelo menos dois segundos. Para uma referência imutável, selecione **Layouts → Salvar disposição atual**. Dê um nome ao layout e mantenha o perfil em **Manual**. Para restaurar automaticamente, use **Vincular às telas atuais**, que troca o modo manual por **Telas e resolução exatas**. Confira a prévia e clique em **Salvar**.
5. Faça o mesmo com o MacBook sozinho. Para aplicar sem automação, escolha o layout pelo menu ou grave seu atalho. **Aplicar** move as janelas sem salvar a edição. **Salvar** grava sem movimentar. Salve antes de trocar de layout.

O perfil exato inclui a tela principal, a posição, o tamanho lógico, a rotação e a escala. **Mesmo hardware** tolera mudanças nessas propriedades. A ordem de escolha é exato, hardware, memória exata, memória do mesmo hardware e alternativo. Dentro de cada nível prevalece a ordem da lista. Se preferir memorizar mudanças diárias, deixe os layouts nomeados em modo manual. Um perfil intencional tem precedência sobre a memória. Nenhuma escolha automática se aplica com identificação ambígua. Defina apelidos distintos antes de salvar em monitores idênticos. Quando falta série confiável, um apelido acompanha a posição lógica entre telas iguais. Confira depois de trocar cabos ou posições.

## Importar os três exemplos

No rodapé da lista de layouts, escolha **Importar** e selecione [Examples/Perfis.json](Examples/Perfis.json). Use **Adicionar**. Os exemplos começam manuais, sem abrir aplicativos. Os identificadores de Codex, Chrome e Hyper Bots foram conferidos nos pacotes locais.

|Perfil|Tela interna|Primeira externa|Segunda externa|
|---|---|---|---|
|Notebook|Codex e Chrome em metades|—|—|
|Escritório|Hyper Bots|Codex ⅔ e Chrome ⅓|—|
|Escritório expandido|Hyper Bots|Codex ⅔ e Terminal ⅓|Chrome|

“Primeira externa” segue a ordem espacial do macOS. Ajuste os destinos de cada regra de acordo com a mesa. O exemplo expandido usa a primeira externa para código, sem supor que ela seja a principal do sistema. Para um perfil com tampa fechada, vincule um layout enquanto apenas as externas estiverem ativas. Para evitar sobreposição na ausência de telas, vincule os perfis antes de ativá-los. Um destino ausente em aplicação manual recai na principal.

## Mover com as setas

Por padrão, **Control + Option + seta** ocupa a metade correspondente da tela. **Control + Option + ⌫** restaura a posição anterior.

Para usar **Control + seta**, abra os atalhos de teclado do Mission Control nos Ajustes do Sistema. Libere as quatro combinações usadas por Mission Control, janelas do aplicativo e mudança de mesa para a esquerda e para a direita. Em **Windows → Shortcuts**, grave **⌃←**, **⌃→**, **⌃↑** e **⌃↓** em **Left**, **Right**, **Top** e **Bottom**. A troca vale para o Mac inteiro e não altera os gestos do trackpad.

Em **Behavior → Extras**, ative **Animate windows** para deslizar a janela com aceleração e desaceleração suaves. O movimento por teclado na mesma tela dura cerca de 0,18 s em janelas compatíveis. O aplicativo respeita **Reduzir Movimento**. Os atalhos, a animação e os perfis salvos são configurações locais de cada Mac.

## Encaixe de vidro

Com o encaixe por arraste habilitado, leve uma janela pela barra de título até a lateral de outra. Quando as duas saliências se unirem, solte. As janelas ficam com a mesma altura e um espaço de 12 pontos. Para dividir uma coluna, aproxime uma terceira janela por baixo ou por cima de uma delas. O mesmo gesto funciona com os eixos invertidos.

Se duas janelas lado a lado já ocupam a altura útil da tela, arraste a terceira pela barra de título até o **ponteiro ficar na metade inferior da coluna desejada**. Solte quando aparecer a prévia em T. Para encaixar em cima, use os 30% superiores. Ao fechar ou arrastar uma janela para fora do último grupo intacto, as demais ocupam o espaço liberado. Minimizar o grupo preserva a disposição.

Segure **⌥** para passar por outras janelas sem encaixar. **Esc** cancela a prévia. As zonas de arraste e os atalhos das bordas da tela têm prioridade. Use janelas visíveis e redimensionáveis na mesma tela. Alguns aplicativos só revelam o tamanho mínimo quando são redimensionados. O Windows recalcula a divisão com as medidas aceitas. Se o grupo ainda não couber, tenta restaurar as posições anteriores.

Em **Layouts → Editar layouts… → Ferramentas**, você pode desligar **Encaixe de vidro**. Se o Mac estiver com **Reduzir Transparência** ativo, há uma opção para usar vidro translúcido só no Windows. **Reduzir Movimento** mantém o encaixe imediato. Para usar o botão amarelo em conjunto, ative **Minimizar e restaurar o último grupo junto** antes de encaixar. Vale para o grupo mais recente enquanto as bordas continuarem juntas e os apps enviarem os eventos de minimização. O Dock usa a animação do sistema.

Se uma janela for maior que o monitor, o encaixe usa a área útil da tela onde está o ponteiro. O conjunto pode encolher, crescer ou mudar de posição para acomodar os tamanhos mínimos informados pelos aplicativos.

## Redimensionar duas ou três janelas juntas

Passe o ponteiro no espaço entre as janelas até aparecer a alça branca. Em uma disposição em T, arraste a divisória longa para ajustar as três janelas. A divisória curta ajusta só as duas janelas da mesma coluna ou linha.

Para dar mais espaço ao navegador que está acima do Terminal, arraste a alça horizontal para baixo. O Terminal muda de tamanho em linhas inteiras. Ao soltar, o Windows ajusta o navegador à altura aceita pelo Terminal e preserva o espaço original entre as janelas.

Encoste duas janelas lado a lado, com topo e base alinhados, ou uma acima da outra, com as laterais alinhadas. Com o encaixe por arraste ligado, passe o cursor sobre a borda comum até aparecer a seta de redimensionamento. Arraste por qualquer lado da divisória para aumentar uma janela e reduzir a outra. As bordas externas ficam no lugar. Você pode passar de 50/50 para 65/35 em um único movimento.

Para ajustar só uma janela, segure **Option (⌥)** antes de arrastar. Para desligar o recurso, abra **Layouts → Editar layouts… → Ferramentas → Redimensionar juntas as janelas com borda comum**. A opção vem ligada e funciona junto com as animações dos atalhos.

As janelas precisam estar visíveis e aceitar redimensionamento na mesma tela. O divisor aceita até 14 pontos de espaço ou dois de sobreposição. Quando duas janelas empilhadas completam a altura da vizinha, arrastar a divisão vertical ajusta as três. Arraste pela parte reta da borda, longe dos cantos. O tamanho mínimo de cada app pode limitar a divisão ao soltar o mouse.

## Alinhar monitores

No menu do Windows, abra **Alinhar monitores…**. Arraste as telas quantas vezes quiser. **Descartar** limpa o rascunho. **Salvar** inicia uma prévia de 15 segundos no macOS. As bordas se encaixam e a barra branca indica a tela principal. Clique em **Manter** para salvar. **Restaurar agora** ou aguardar 15 segundos devolve as telas às posições anteriores. A prévia pode deslocar janelas abertas e preserva as resoluções e a tela principal.

Use **Ajustar o mouse…** para calibrar o movimento. Com o MacBook abaixo de dois monitores lado a lado, o guia tem duas etapas.

1. Olhe para os monitores externos. Use **Subir** e **Descer** até que a linha amarela fique na mesma altura da azul.
2. Clique em **Próximo → MacBook**. Use **Esquerda** e **Direita** para colocar a linha amarela logo abaixo da divisão entre os monitores. Suba o ponteiro dos dois lados da linha para testar os dois caminhos e clique em **Concluído**.

Com o movimento contínuo ativo, a divisão funciona nos dois sentidos. Volte para **Disposição** e clique em **MacBook sob a divisão** para colocar essa organização no rascunho. A calibração do mouse é salva a cada ajuste. Para configurar pares individuais, use **Avançado**. Em outras disposições, os controles abaixo aparecem diretamente.

Selecione duas telas vizinhas e confira as diagonais em polegadas. Arraste uma das telas ou alinhe pelo topo, centro ou base. Para telas empilhadas, escolha esquerda, centro ou direita.

Clique em **Testar com linha**. Use as setas de ajuste fino até a linha azul ficar reta entre as duas telas. Mova o controle deslizante para conferir outros trechos da borda. Se a linha coincidir em uma ponta e desviar na outra, confira as duas diagonais. Ative o movimento contínuo para testar o ponteiro. Com a janela de alinhamento em foco, **Esc** oculta a linha. O Windows salva as mudanças por conjunto de telas e preserva a disposição do macOS.

## Passagens entre telas

Abra **Layouts → Editar layouts… → Passagens** e ative **Passagens entre telas**. Quando duas telas compartilham só parte de uma borda, continue empurrando o ponteiro contra o trecho bloqueado para atravessar. Também dá para levar uma janela pela barra de título. Segure **Option (⌥)** para ignorar as passagens. Com **Movimento contínuo** desligado, as travessias normais do macOS continuam iguais.

Ative **Movimento contínuo** para manter a altura ou a posição horizontal do ponteiro entre telas vizinhas. Em **Posição física**, confira as diagonais em polegadas e arraste as telas para reproduzir sua mesa. Use os controles em milímetros para o ajuste fino. O mapa começa com os centros alinhados. Os ajustes ficam salvos por conjunto de telas e preservam a disposição do macOS. Onde a outra tela não alcança, valem o comportamento do macOS e as regras das bordas bloqueadas.

Em **Bordas bloqueadas**, selecione um trecho cinza no mapa ou use **Saída**. Arraste as pontas azuis para limitar a faixa de saída e as laranjas para ajustar onde o ponteiro chega. Quando houver mais de uma tela vizinha desse lado, escolha o destino em **Entrada**. O Windows salva os ajustes por conjunto de telas. **Restaurar automático** redefine a passagem selecionada.

## Editor, atalhos e ferramentas

- Use **+ → Capturar…** para todas, tela ativa, aplicativo ou seleção múltipla com ⌘. O título só é guardado quando solicitado. A busca, os botões de ordenar e a duplicação ficam à esquerda. Selecione uma regra e arraste o retângulo ou o controle inferior direito. X e Y crescem para a direita e para baixo, em pontos lógicos ou porcentagem da área útil. A troca de unidade converte o retângulo visível e o ancora no canto superior esquerdo.
- Use um bundle ID ou `*` como curinga. **Restantes** inclui todas as janelas ainda disponíveis. Um título pode ser exato, trecho, expressão regular ou similaridade por palavras. Se janelas indistinguíveis forem fechadas e recriadas, sua identidade anterior não pode ser garantida. A abertura de apps é opcional. O prazo de espera é de seis segundos, sem garantia de abas, documentos ou sessões.
- Grave **Alternar layouts** para mudar de perfil com uma combinação. As setas opcionais oferecem ⌃⌥⌘ e outras combinações. Quando há conflito, o app informa os atalhos recusados. A sequência expira em 1,6 s ou ao trocar de janela. Direita seguida de cima forma o canto superior direito. A mesma direção pode variar largura, mudar de tela ou parar. **Maximizar ou restaurar** não usa tela cheia nativa.
- Em **Ferramentas**, adicione uma grade ou ⅔ + ⅓. O arraste nativo do app precisa estar habilitado. Segure ⇧ ao mover pela barra de título, solte na prévia ou cancele com Esc. Vence a primeira zona aplicável da lista. Variações específicas de monitor têm precedência sobre resolução, orientação e medidas gerais. Favoritas e layouts aparecem em **Ações rápidas** próximo ao cursor. A sequência de uma ação personalizada reinicia após dois segundos.
- Gestos ficam desligados inicialmente. Posicione o cursor, mantenha os modificadores selecionados, desloque e solte. Para mover livremente, mantenha ⌥ antes da combinação. Para redimensionar, mantenha ⇧. A prévia é aplicada ao soltar. Esc cancela. O trackpad funciona como ponteiro. O botão central opcional preserva o clique original.
- **Dividir duas** e **Uma grande e duas pequenas** usam a janela ativa e outras visíveis da mesma tela. **Preencher** procura o maior retângulo encostado à borda pedida, sem sobrepor outras janelas, com mínimo de 80 × 60 pt ou o mínimo do app. Sem candidato, preserva a posição. Uma regra com bundle do app, destino e **Restantes** posiciona todas as suas janelas na mesma zona.
- Habilite o Todo Mode nos ajustes de comportamento. Escolha app, janela, lado, unidade e largura nos controles existentes. **Ferramentas** acrescenta a tela de destino. A reserva tem teto de 75%. O painel não força a ordem de sobreposição.

## Recuperação e privacidade

**Pausar 15 min** impede automatismos. **Desfazer layout** recupera o último lote com alterações enquanto a janela original estiver disponível. O histórico dos comandos tradicionais é independente. As gavetas usam a minimização do macOS. Clique na aba ou use **Recuperar todas as janelas**. O Dock continua disponível. O diário tenta recuperar apenas correspondências únicas de app e frame na próxima abertura. Janelas com correspondência ambígua devem ser restauradas no Dock.

Em `~/Library/Application Support/local.janelinhas.windows/`, os arquivos `layouts.json`, `memory.json` e `drawers.json` são independentes. A memória guarda até 32 configurações, sem títulos. Desligá-la interrompe novas capturas. O diagnóstico em **Resultados** exporta índices de regras e resultados. A exportação completa de layouts pode incluir títulos autorizados e dados dos monitores. A importação dos atalhos tradicionais usa o JSON em **Ajustes do app**. São criados backups locais antes da substituição.

A transferência manual em **Ferramentas** usa uma pasta escolhida pelo usuário, que pode estar no iCloud Drive. A publicação envia apenas os layouts marcados, retirando títulos, variações e identificadores de tela. Nomes e rótulos definidos pelo usuário ainda são compartilhados. Receber pede confirmação para mesclar por UUID e desliga abertura, ocultação e perfis automáticos recebidos. O Finder cuida da replicação. Não há resolução automática de edições simultâneas. Dados locais continuam disponíveis sem iCloud.

## Automação

Com o app aberto, habilite **Permitir comandos janelinhas://** apenas se confiar nas origens das URLs. Outros apps e links externos podem solicitar as mesmas ações. Não há servidor HTTP. O comando `list` local lê apenas o arquivo do fork e imprime UUIDs e nomes. A URL `janelinhas://workspace?name=list` abre o editor. Para Atalhos do macOS use a ação Abrir URLs.

```sh
Scripts/windows list
Scripts/windows apply UUID
Scripts/windows save
Scripts/windows undo
```

## Compilar, testar e reverter

Requer Xcode 27.3 no ambiente verificado. O aplicativo gerado é Windows. MASShortcut está fixado na revisão 30e95b68937745394bebcdf4f72fa4ce2d90cdb5. A primeira resolução precisa de acesso ao GitHub.

```sh
Scripts/build.sh
Scripts/test.sh
```

Pacote em `.build/Windows/Windows-0.2.23-universal.zip`. O script verifica uma extração temporária fora da pasta sincronizada para impedir que FinderInfo, acrescentado pelo File Provider, invalide a verificação estrita. Assinatura local ad hoc. Distribuição externa exige identidade Developer ID Application, assinatura própria, notarização e revisão da marca. Sem Sparkle e sem canal oficial. Para reverter, encerre Windows, restaure um JSON pelo painel correspondente ou crie um worktree de uma revisão anterior com `git worktree add ../Windows-P0 windows-p0`.

Consulte os [resultados dos testes](Docs/Testes.md).
