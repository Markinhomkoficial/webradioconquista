# Live Call

Plugin para o **OBS Studio 33.0 ou superior** (Windows x64) que recebe convidados e repórteres ao vivo nas transmissões, no estilo do vMix Call. O convidado entra pelo navegador, com um link e sem instalar nada. Ele aparece como uma fonte no OBS e recebe de volta o retorno do programa.

Uso exclusivo da emissora.

## Instalar

1. Abra a aba **Actions** do repositório e entre na execução mais recente de **Live Call - Windows**. Baixe o artefato `live-call-windows-x64`.
2. Feche o OBS e execute `live-call-windows-x64-setup.exe` como administrador.
3. Abra o OBS. O plugin aparece em **Ferramentas > Gerenciador de Plugins** como "Live Call".

O instalador usa o formato novo de plugins do OBS 33:

```
C:\ProgramData\obs-studio\plugins\live-call\bin\64bit\live-call.dll
C:\ProgramData\obs-studio\plugins\live-call\data\
```

Para desinstalar, use **Configurações do Windows > Aplicativos > Live Call para OBS Studio**.

## Como funciona

| Parte | Onde roda | O que faz |
|---|---|---|
| Plugin Live Call | PC do OBS | Recebe os convidados como fontes nativas (WebRTC), envia o retorno e mostra o painel de chamadas |
| Página do convidado | VPS da emissora | VDO.Ninja auto-hospedado: o convidado abre o link, libera câmera e microfone e entra |
| Sinalização + TURN | VPS da emissora | Conecta o convidado ao OBS e retransmite a mídia quando a rede do convidado bloqueia a conexão direta |

Enquanto a VPS não estiver configurada, o plugin usa os servidores públicos do VDO.Ninja para testes.

## Compilação

A compilação roda no GitHub Actions (`.github/workflows/live-call-windows.yml`) a cada push na branch `live-call`. Uma tag `lc-vX.Y.Z` também gera um Release com o instalador.

- **SDK:** o plugin é compilado contra o OBS 32.2.0, a mesma base binária (FFmpeg 8) do OBS 33.
- **Validação:** um passo carrega a DLL nos runtimes oficiais do OBS 33.0.0 e 33.0.3. Se o OBS 33 não aceitar o plugin, a compilação falha.

## Origem e licença

O Live Call é derivado do [ninja-obs-plugin](https://github.com/steveseguin/ninja-obs-plugin) (VDO.Ninja Community) e é distribuído sob a mesma licença, **AGPL-3.0-only** (veja `LICENSE` e `THIRD_PARTY_LICENSES.md`). O README original está em `docs/README-upstream-vdoninja.md`.
