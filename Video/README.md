# Windows em ação

A animação de 18,5 segundos usa três janelas ilustrativas. O movimento de aproximação usa as regras de encaixe, a geometria do vidro e a mola de `GlassJoin` e `GlassSurface` do aplicativo. A câmera, o cursor, o Dock e a minimização são animados para a demonstração. Não há captura de tela ou áudio.

## Três monitores

A animação de 19 segundos mostra o painel de disposição, a edição do rascunho e a confirmação. O exemplo usa as resoluções lógicas de um HDMI de 1920 × 1080, um ultrawide de 3440 × 1440 e um MacBook de 1512 × 982. A divisão no MacBook fica a 395 pontos da esquerda. A segunda cena mostra a passagem para cada lado e a altura de chegada entre as telas externas. O renderizador usa `DisplayArrangement`, `ThreeDisplayDesk` e `PhysicalDisplay` com medidas ilustrativas fixas e um cursor animado. Nenhuma tela real é gravada ou reposicionada.

## Renderizar no macOS

Com Xcode e FFmpeg com libx264 disponíveis, execute na raiz do projeto.

```sh
Scripts/test.sh
Video/render.sh
```

A compilação de teste fornece o módulo Swift usado pelo renderizador. As imagens usam a ilustração de `Site/madeira.svg`, os ícones de aplicativos do Mac e os símbolos do sistema. Para conferir quadros específicos sem gerar os dois filmes, execute `Video/render.sh frames pt-BR 4.6 8.4 11 15.85` ou substitua `pt-BR` por `en`.

Os arquivos ficam em `build/Film/Windows-pt-BR.mp4` e `build/Film/Windows-en.mp4`. Cada vídeo de janelas tem 1110 quadros em 1080 × 1080 a 60 fps. A câmera e o ponteiro voltam às posições iniciais para a reprodução contínua.

Os filmes dos monitores ficam em `build/Film/Arrange-pt-BR.mp4` e `build/Film/Arrange-en.mp4`. Cada um tem 1140 quadros na mesma resolução e taxa de quadros. Use `FILM=Arrange Video/render.sh` para gerar apenas o novo vídeo nos dois idiomas, ou `FILM=Arrange Video/render.sh frames pt-BR 4.3 10 16.5` para revisar quadros.

## Site local

O script `Scripts/preview-site.sh` verifica a assinatura, o comprovante de notarização e a soma SHA-256 do DMG de distribuição em `build/Notarized/` e monta a prévia em `build/Site/`. Ele não envia nada à internet. O site usa o idioma ativo para escolher o filme. Os links `?lang=pt-BR#video` e `?lang=en#video` abrem o player diretamente. Para testar apenas o site e os vídeos, sem o pacote de distribuição, copie `Site/` e os quatro MP4 para uma pasta de prévia separada. Os links do aplicativo e da soma SHA-256 dependem dos arquivos correspondentes.

Para testar a reprodução no Mac, execute `Scripts/preview-site.sh --serve` e abra `http://127.0.0.1:8341/`. A opção usa Ruby com WEBrick para atender pedidos de trechos do MP4. Isso permite avançar o vídeo e preservar a posição ao trocar de idioma.

O endereço `?lang=pt-BR#monitores` abre o filme dos monitores. O vídeo toca uma vez, sem som, e dá lugar ao simulador no mesmo espaço. **Experimentar** pula a apresentação e **Rever vídeo** volta ao início. Com redução de movimento ou bloqueio de reprodução automática, use **Reproduzir**. O endereço `?lang=pt-BR#demo` abre o simulador diretamente.

## Preparar o site para distribuição

O site aponta para o DMG 0.2.23. O script de notarização exige o DMG assinado da versão de distribuição e o arquivo de soma com o mesmo nome acrescido de `.sha256`, ambos em `build/`. Para verificar o pacote local sem enviar nada, use `Scripts/notarize.command --check`.

Com o envio autorizado, defina `NOTARY_PROFILE` com o nome de um perfil do Chaves e execute `Scripts/notarize.command`. O script registra o ID da submissão por SHA-256 em `.build/notary/`. Se a análise exceder 30 minutos, execute o mesmo comando para retomar. Após a aprovação, ele anexa o comprovante a uma cópia do DMG, valida as assinaturas do disco e do app, consulta o Gatekeeper e recalcula a soma de distribuição. O hash da cópia final difere daquele do envio à Apple.

Execute `Scripts/preview-site.sh` para criar `build/Site/` somente com os arquivos de distribuição. Essa etapa preserva a prévia anterior em `.build/`. Para publicar em `windows.hypercubelabs.xyz`, confira os arquivos gerados e execute `npx wrangler@4 deploy` na raiz do repositório com a conta da Hypercube Labs.
