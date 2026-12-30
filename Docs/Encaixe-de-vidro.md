# Encaixe de vidro no Windows

A [demonstração de David Oti](https://x.com/iamdavidoti/status/2138235111103770871) mostra o encaixe em dois eixos, o divisor e o recolhimento para o Dock. O [download oficial](https://morphglass.app/download) entregou o MorphGlass 1.0.11. O código do Windows foi escrito em Swift a partir das medidas visuais e da infraestrutura de arraste já existente no projeto.

## O que a gravação mostra

| Trecho | Observação | Implementação no Windows |
|---|---|---|
| 4,27–5,05 s | As duas bordas se projetam e se unem. | A prévia começa a 112 pt. A ponte liga os contornos a 68 pt, com duas curvas de Bézier por lado. |
| 5,48–5,98 s | A segunda janela alinha o topo e a base com leve retorno. | Mola amortecida com frequência angular natural de 13,9 rad/s e razão de amortecimento de 0,75. O último quadro usa o destino exato. |
| 7,8–9,5 s | Uma terceira janela entra por baixo. | A coluna se divide e o lado oposto se estende até caber na área útil. |
| 10–14 s | A divisória responde ao ponteiro. | O macOS redimensiona a janela sob o ponteiro. O Windows ajusta as vizinhas e mostra a alça durante o arraste. |
| 14,52–15,05 s | O conjunto se recolhe para os ícones. | A opção de grupo sincroniza a minimização e a restauração. A trajetória é a do Dock do macOS. |

A gravação tem zoom. As distâncias em pontos e os parâmetros da mola são estimativas. Não há confirmação da fórmula original. O brilho do Windows desaparece depois do gesto. A ponte usa uma máscara que exclui o conteúdo das janelas. Não exige capturar a tela.

## Registro do REA

A análise estática usou a fatia arm64 do executável do DMG, montado somente para leitura. O aplicativo de referência não foi executado. A assinatura do pacote foi verificada com codesign. A coleta do REA está no arquivo local `build/Referencia/REA-MorphGlass-1.0.11.json`, fora do controle de versão.

| Artefato | SHA-256 |
|---|---|
| MorphGlass-1.0.11.dmg | `415a02aab234065009fbf03bf4223352e68a08e7b254e080e6fa84a47db25231` |
| Executável arm64 | `7731ace41f183c991143a9994d6d83c1af1c890ddc99c8cd5d3ef3a517c76248` |

- **Importações verificadas** em `inspect_macho`, evidência `ev_694553078a25eba6a9713d46f713071d70c6bb46ba0f29265dd9cfe37a2b8d7c`. Incluem NSGlassEffectView, NSVisualEffectView, glassEffect, Animation.spring, operações de CGPath e acesso de leitura e escrita via AXUIElement.
- **Metadados verificados** em `inspect_native_dispatch_metadata`, evidência `ev_69e73e36e66b8d7ac9012bd25adc45f902dcef9f6984c551652881278a73eb84`. O REA decodificou 547 declarações Swift, incluindo Growing, SpreadPanel, Liquid e Spring. Growing apresenta campos de origem, destino, ícone, aparência e imagem. A cobertura de offsets de variáveis de instância e de despacho dinâmico foi parcial.
- **Limites da análise**. Os símbolos são compatíveis com transições em painéis. Não foi possível associar essas APIs a um caminho de execução específico do encaixe triplo na versão pública. Não havia provedor de descompilação configurado. A animação do Dock do vídeo e a presença desse recurso na versão distribuída continuam sem confirmação.

## Verificação

Os testes em `GlassJoinTests` cobrem fusão, separação, oclusão, limites de tela, tamanhos mínimos, os dois eixos, curva de movimento e janelas AppKit temporárias. `SharedDividerTests` cobre pares e formações em T. Um ensaio local com o módulo de depuração e três janelas de outro processo AppKit confirmou os dois encaixes, o deslocamento de 65 pt do divisor e a minimização e restauração do grupo. O ensaio acionou o controlador diretamente e simulou o deslocamento inicial da borda. O arraste físico e apps com restrições próprias de tamanho podem produzir resultados diferentes.

A prévia MP4 local usa janelas ilustrativas, a geometria do módulo de depuração e sua curva de movimento. A composição de cores ilustra o vidro translúcido. O material real depende do macOS e do fundo.

### Verificação da versão 0.2.1

Em um monitor com área útil de 1512 × 886 pt, um processo AppKit separado abriu janelas de 1642 pt de largura ou 1016 pt de altura. O encaixe manteve o par na área útil nos quatro casos, alternando a janela maior entre a arrastada e a de destino. O teste também cobriu uma janela alinhada à borda direita. Quando o AppKit recusou a redução direta para a largura da tela, uma etapa intermediária menor permitiu concluir o ajuste.

Em uma formação em T, eventos de mouse simulados na própria alça moveram a divisória longa em 65 pt e depois em −104 pt. A curta mudou as alturas da coluna direita em 34 pt. A folga de 12 pt permaneceu entre as janelas. Os eventos foram entregues à NSView do teste, sem movimentar o ponteiro do usuário.

### Verificação da versão 0.2.2

O teste `testMovieSequence` repete os dois encaixes de `Video/Film.swift` e arrasta as duas divisórias nos dois sentidos. Os deslocamentos a partir do ponto inicial são +119, −99 e +49 pt na divisória vertical e +66 e −28 pt na horizontal. A janela da esquerda termina com 709 × 624 pt. As duas da direita ficam com 407 × 278 e 407 × 334 pt, com 12 pt de intervalo.

O botão amarelo usa o primeiro movimento da janela no Dock para acionar as outras janelas do último grupo. A animação pode alargar a janela antes de encolher, caso coberto por `testDockMotionIncludesInitialGenieStretch`. Se o app não expuser o botão ou o movimento inicial não for detectado, o Windows aguarda a notificação de minimização do macOS. Nesse caso, as demais janelas podem começar mais tarde.

Na versão universal assinada em Aplicativos, um ensaio com eventos de mouse do macOS em três processos AppKit descartáveis confirmou as prévias, os dois encaixes e as cinco posições das divisórias. Com um clique no botão amarelo da janela esquerda, o intervalo entre a primeira e a última notificação `NSWindowWillMiniaturize` caiu de 604 para 65 ms. Ao restaurar a terceira janela por Acessibilidade, as três voltaram às posições e dimensões acima. Esses tempos são medições locais. O Dock controla a trajetória e o tempo da animação.

### Verificação da versão 0.2.3

O teste de arraste no monitor HDMI de 1920 × 1080 pt usou o Terminal da Apple, o Chrome e o Hyper Bots. A preparação definiu as posições de partida. Eventos de mouse do macOS moveram a barra de título do Terminal. A versão instalada exibiu a prévia e fez o encaixe ao soltar, sem reposicionamento externo depois da soltura.

- Com o Chrome já na parte superior da coluna, soltar o Terminal no espaço abaixo restaurou a divisão anterior.
- Com o Chrome de 585 × 1080 pt à direita, soltar o Terminal de 877 × 499 pt sobre a metade inferior do navegador formou o T. O Terminal aceitou 583 × 529 pt para o pedido de 585 × 534 pt. O Windows ajustou o Chrome para 583 × 539 pt e o Hyper Bots para 1325 × 1080 pt.

Nos dois casos, a distância entre as janelas ficou em 12 pt. O detector encontrou três janelas na divisória vertical e duas na horizontal. Os testes de regressão estão em `GlassJoinTests`.

### Verificação da versão 0.2.4

O Terminal da Apple arredonda tamanhos para linhas e colunas inteiras. Na configuração testada no HDMI, cada linha media 15 pt. A versão anterior guardava alguns desses arredondamentos como mínimos permanentes durante o gesto. Um arraste de 150 pt pela alça horizontal deixou a altura do navegador inalterada.

A divisória agora usa o tamanho aceito na amostra atual e distingue o arredondamento dos limites informados pelo aplicativo. Enquanto o ponteiro se move, o espaço entre as janelas pode absorver parte de uma linha. Ao soltar, a divisória volta a usar o intervalo original. Se o Terminal recusar uma pequena redução com a base ancorada, o Windows tenta redimensioná-lo ligeiramente acima e realinha a base.

Os testes de regressão em `SharedDividerTests` cobrem passos de sete pontos na largura, quinze na altura, inversão do arraste, arredondamento para cima e preservação da borda externa.

Na versão instalada, a alça horizontal foi movida 105 pt nos dois sentidos por eventos de mouse. O navegador variou entre 839 e 734 pt de altura e o Terminal entre 229 e 334 pt. O WindowServer registrou 48 mudanças de altura em cada direção, sem inversão do navegador. As três janelas retornaram às alturas iniciais. O maior intervalo observado entre mudanças de altura foi de 75 ms.

A alça vertical agora acompanha o ponteiro separadamente das escritas de tamanho. Aplicativos diferentes podem receber ajustes simultâneos. Em um deslocamento de 140 pt durante cerca de 0,87 s, a mediana do intervalo entre mudanças de largura do Hyper Bots caiu de 56 para 23 ms entre as duas últimas compilações locais. O retorno foi interrompido e as larguras iniciais foram restauradas por Acessibilidade. As medições usam amostras de geometria e dependem dos aplicativos e da carga do Mac.

### Verificação da versão 0.2.5

No HDMI de 1920 × 1080 pt, a divisão inicial da coluna direita propôs 534 pt por janela. O Spotify não informou um mínimo por Acessibilidade e aceitou 600 pt. O Windows recalculou a coluna, deixando o Chrome com 468 pt em cima, um intervalo de 12 pt e o Spotify com 600 pt embaixo. O Hyper Bots manteve 1108 × 1080 pt à esquerda. O teste passou pela prévia e pela liberação do encaixe com as janelas reais.

Com três janelas descartáveis de aplicativos independentes, fechar a janela inferior expandiu a superior para a coluna toda. Fechar a janela da esquerda expandiu as duas da direita. Retirar a janela superior expandiu a inferior. Ao fechar mais uma janela, a última ocupou toda a área original do grupo. Minimizar o grupo mantém os espaços reservados.

A divisória de três janelas desenha uma faixa estreita de vidro durante o arraste. A alça consulta os três retângulos em uma única chamada ao WindowServer por amostra. Em dois ensaios de 90 passos com janelas descartáveis, a mediana do tempo por atualização passou de 4,5–5,6 ms para 3,4–3,7 ms. O percentil 95 passou de 8,5–11,7 ms para 5,0–6,5 ms. O teste mede a atualização do mecanismo, a leitura das posições e a chamada de desenho. A latência de apresentação do monitor e a carga dos aplicativos reais podem variar.

### Verificação da versão 0.2.6

Na versão 0.2.5, arrastar o Terminal da Apple de 821 × 709 pt para baixo do Chrome de 800 × 877 pt exibia a prévia no HDMI. Ao soltar, o Terminal ultrapassava a borda inferior e ignorava o pedido de 800 × 191 pt. O Windows interpretava os 709 pt como mínimo. Os 359 pt restantes eram insuficientes para o Chrome, que aceitou no mínimo 375 pt nesse teste.

A versão 0.2.6 repete a operação mais para dentro da área útil antes de inferir o tamanho mínimo. O Terminal aceitou 800 × 184 pt e o navegador recebeu os 7 pt restantes. A zona de encaixe inferior também inclui a metade inferior da coluna quando existe uma vaga embaixo do navegador.

Dois arrastes pela barra do Terminal com eventos de mouse no aplicativo instalado confirmaram o encaixe. O primeiro terminou no espaço livre e o segundo sobre a parte inferior do Chrome. Em ambos, o Hyper Bots manteve 1108 × 1080 pt à esquerda, o Chrome ficou com 800 × 884 pt e o Terminal com 800 × 184 pt à direita. As duas divisórias foram reconhecidas.

### Verificação da versão 0.2.7

Uma coluna já preenchida recebia imediatamente a prévia final de 12 pt. A distância entre as bordas pulava toda a faixa de aproximação. Agora, em encaixes diretos, os dois contornos voltados um para o outro se aproximam durante 300 ms. A ponte aparece a 68 pt e a coluna vizinha mantém sua geometria. As aproximações comuns continuam respondendo à distância física das janelas. Soltar antes do fim inicia o encaixe imediatamente e a transição continua durante o ajuste. A opção Reduzir Movimento mantém a prévia imediata.

Os testes verificam a máscara de vidro em diferentes fases da união, nos dois sentidos da coluna, e o movimento das bordas laterais. No HDMI, a máscara passou de separada a conectada e repetiu a transição ao voltar durante o desaparecimento da primeira prévia. Cancelar ocultou a camada sem alterar as posições das janelas.

Na versão assinada instalada, um arraste curto pela barra do Terminal no HDMI exibiu a prévia antes da liberação. O grupo manteve as medidas de 1108 × 1080 pt, 800 × 884 pt e 800 × 184 pt, com as duas divisórias disponíveis.
