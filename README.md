# MenuBar Stats

Uso de CPU e memória com mini gráficos na barra de menus do macOS.

- **Barra:** CPU e memória em % com os últimos 30 s. A cor da memória segue a pressão de memória do sistema (verde, laranja, vermelho).
- **Clique:** painel com 2 min de histórico, usuário/sistema, GB usados, swap, top processos por CPU ou memória, e opção de abrir ao iniciar sessão.

Lê os dados direto do kernel (`host_statistics`, `sysctl`), com o mesmo critério de "Memória usada" do Monitor de Atividade.

## Cores e estilo

Pelo botão de paleta no rodapé do painel: toque numa cor para ver as cores prontas, o automático ou "outra cor" (janela de cores do macOS). A barra muda na hora.

As escolhas ficam em `~/Library/Application Support/MenuBarStats/preferences.json`, criado no primeiro uso. Quem preferir pode editar o arquivo direto; ao salvar, a barra muda em até 1 s, sem reiniciar.

```json
{
  "cpu_color": "auto",
  "graphic_cpu_color": "auto",
  "mem_color": "auto",
  "graphic_mem_color": "pressure",
  "label": "text"
}
```

| Chave | O que pinta | Valores |
|---|---|---|
| `cpu_color` | rótulo e percentual da CPU | `"auto"` (segue o tema) ou cor |
| `graphic_cpu_color` | gráfico da CPU (barra e painel) | `"auto"` (azul) ou cor |
| `mem_color` | rótulo e percentual da memória | `"auto"` ou cor |
| `graphic_mem_color` | gráfico da memória | `"pressure"` (verde/laranja/vermelho conforme a pressão) ou cor |
| `label` | rótulo acima do % | `"text"` (CPU/MEM) ou `"icon"` (chip e pente de memória) |

Cores em hexadecimal: `"#FFD60A"`, `"#FFF"` ou com transparência `"#FFFFFF99"`. Valor inválido aparece como aviso no painel e usa o padrão.

## Idiomas

Português do Brasil (base), inglês e espanhol. O app segue o idioma do macOS.

Os textos ficam em `Resources/<idioma>.lproj/Localizable.strings`; a chave é a frase em português usada no código com `L("…")`. Para um idioma novo, copie a pasta `pt-BR.lproj`, traduza os valores e adicione o código do idioma em `CFBundleLocalizations` no `Resources/Info.plist`. O `build.sh` roda `tools/check_localizations.py`, que falha se faltar alguma frase.

## Compilar

```bash
./build.sh           # gera build/MenuBarStats.app
./build.sh install   # e copia para /Applications
open build/MenuBarStats.app
```

Precisa só das Command Line Tools (Swift 5.9+), macOS 13+.

Para conferir o visual sem abrir: `build/MenuBarStats.app/Contents/MacOS/MenuBarStats --snapshot pasta/` grava PNGs da barra e do painel.
