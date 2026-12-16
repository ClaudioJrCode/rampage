# RAMpage

> Don't f\*ck my Mac.

Descubra quem está detonando seu Mac: uso de CPU e memória com mini gráficos na barra de menus do macOS, e os processos culpados a um clique.

- **Na barra:** CPU e memória em %, com gráfico das últimas 30 leituras rolando suave.
- **Ao clicar:** painel com as últimas 120 leituras (2 a 6 minutos), CPU de usuário e sistema, memória em GB, swap, pressão de memória e os processos que mais gastam CPU ou memória. A CPU de cada processo aparece em % do Mac inteiro, na mesma escala do total (o Monitor de Atividade conta por núcleo, então lá os números são maiores).
- **Cores:** escolha as cores da barra pela paleta do painel, inclusive "Por uso" (verde, amarelo e vermelho conforme o percentual).
- **Leve:** cerca de 1% de um núcleo atualizando a cada 1 s, ou 0,4% a cada 3 s (o Mac tem vários núcleos: num de 8, isso é 0,14% e 0,05% do total).
- **Idiomas:** português do Brasil, inglês e espanhol, seguindo o idioma do Mac.

## Instalar

Cole no Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/ClaudioJrCode/rampage/main/install.sh | bash
```

O instalador baixa o código, compila no seu Mac e coloca o app em `/Applications`. Como o app é compilado na sua máquina, o macOS não bloqueia a abertura.

**Requisitos:** macOS 13 (Ventura) ou mais novo e as Command Line Tools da Apple. Se elas não estiverem instaladas, o instalador abre a instalação; quando terminar, rode o comando de novo.

**Atualizar:** rode o mesmo comando.

**Abrir ao ligar o Mac:** clique no RAMpage na barra e marque "Abrir ao iniciar sessão" no rodapé do painel.

### Desinstalar

Desmarque "Abrir ao iniciar sessão" no painel, clique em "Sair" e rode:

```bash
rm -rf /Applications/RAMpage.app ~/Library/Application\ Support/RAMpage
```

## Cores e atualização

Clique no ícone de paleta no rodapé do painel e toque numa das cores (texto e gráfico, da CPU e da memória). Dá para escolher:

- **Automático:** segue o tema da barra. No gráfico da memória, a cor segue a pressão de memória do sistema.
- **Por uso:** verde até 50%, amarelo perto de 70%, vermelho a partir de 90%. No gráfico, cada pico fica com a cor da sua altura.
- **Cores prontas** ou **outra cor** pela janela de cores do macOS.

Na mesma tela, **Atualizar a cada** escolhe de quanto em quanto tempo o RAMpage lê CPU e memória: 1, 2 ou 3 segundos. Com 3 s ele gasta cerca de um terço da CPU, e a animação continua suave porque o gráfico anda mais devagar.

As escolhas ficam em `~/Library/Application Support/RAMpage/preferences.json`. Também dá para editar esse arquivo direto; ao salvar, a barra muda em até 1 segundo.

```json
{
  "cpu_color": "auto",
  "graphic_cpu_color": "auto",
  "mem_color": "auto",
  "graphic_mem_color": "pressure",
  "label": "text",
  "interval": 1
}
```

| Chave | O que pinta | Valores |
|---|---|---|
| `cpu_color` | rótulo e percentual da CPU | `"auto"`, `"usage"` ou cor |
| `graphic_cpu_color` | gráfico da CPU | `"auto"` (azul), `"usage"` ou cor |
| `mem_color` | rótulo e percentual da memória | `"auto"`, `"usage"` ou cor |
| `graphic_mem_color` | gráfico da memória | `"pressure"`, `"usage"` ou cor |
| `label` | rótulo acima do % | `"text"` (CPU/MEM) ou `"icon"` |
| `interval` | segundos entre leituras | `1`, `2` ou `3` (número, sem aspas) |

Cores em hexadecimal: `"#FFD60A"`, `"#FFF"` ou com transparência `"#FFFFFF99"`. Um valor inválido aparece como aviso no painel e o padrão é usado no lugar.

## Desenvolvimento

```bash
git clone https://github.com/ClaudioJrCode/rampage.git
cd rampage
./build.sh           # gera build/RAMpage.app
./build.sh install   # e copia para /Applications
```

Os dados vêm direto do kernel (`host_statistics`, `sysctl`), com o mesmo critério de "Memória usada" do Monitor de Atividade. Os gráficos são desenhados com Core Graphics, sem Swift Charts, para gastar pouca CPU.

Para conferir o visual sem abrir o app, `build/RAMpage.app/Contents/MacOS/RAMpage --snapshot pasta/` grava imagens da barra e do painel em tema claro e escuro.

### Idiomas

Os textos ficam em `Resources/<idioma>.lproj/Localizable.strings`. A chave é a frase em português usada no código com `L("…")`. Para um idioma novo, copie a pasta `pt-BR.lproj`, traduza os valores e adicione o código do idioma em `CFBundleLocalizations` no `Resources/Info.plist`. O `build.sh` roda `tools/check_localizations.py`, que falha se faltar alguma frase.

## Licença

[MIT](LICENSE)
