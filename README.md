<img src="docs/icon.png" width="128" alt="Ícone do RAMpage">

# RAMpage

[![CI](https://github.com/ClaudioJrCode/rampage/actions/workflows/ci.yml/badge.svg)](https://github.com/ClaudioJrCode/rampage/actions/workflows/ci.yml)

> Don't f\*ck my Mac.

Descubra quem está detonando seu Mac: CPU, memória, disco, energia e rede com mini gráficos na barra de menus do macOS, e os processos culpados a um clique.

- **Na barra:** você escolhe os gráficos: CPU (%), memória (%), disco (MB/s lidos e gravados), energia (consumo do Mac em watts) e rede (MB/s recebidos e enviados), cada um com as últimas 30 leituras rolando suave. Disco e rede têm gráfico espelhado: zero no meio, leitura e download para cima, gravação e upload para baixo. Começa com CPU e memória.
- **Ao clicar:** painel com as últimas 120 leituras (2 a 6 minutos) de cada gráfico da barra e seus detalhes (CPU de usuário e sistema; memória em GB, swap e pressão; leitura, gravação e espaço livre; bateria e tempo restante; download e upload), mais os processos que mais gastam CPU ou memória. A CPU de cada processo aparece em % do Mac inteiro, na mesma escala do total (o Monitor de Atividade conta por núcleo, então lá os números são maiores).
- **Ajustes:** pela engrenagem do painel, escolha os gráficos da barra e suas cores, inclusive "Por uso" (verde, amarelo e vermelho conforme o percentual). Com mais de 2 gráficos, o painel abre em duas colunas.
- **Leve:** só lê o que está na barra. Com CPU e memória, cerca de 1% a 1,4% de um núcleo atualizando a cada 1 s, ou 0,4% a cada 3 s; com os 5 gráficos, cerca de 3% a cada 1 s (num Mac de 8 núcleos, isso é 0,38% do total).
- **Idiomas:** português do Brasil, inglês e espanhol, seguindo o idioma do Mac.

## Instalar

Cole no Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/ClaudioJrCode/rampage/main/install.sh | bash
```

O instalador baixa o código, compila no seu Mac e coloca o app em `/Applications`. Como o app é compilado na sua máquina, o macOS não bloqueia a abertura.

**Requisitos:** macOS 13 (Ventura) ou mais novo e as Command Line Tools da Apple. Se elas não estiverem instaladas, o instalador abre a instalação; quando terminar, rode o comando de novo.

**Atualizar:** rode o mesmo comando.

**Abrir ao ligar o Mac:** clique no RAMpage na barra e abra os Ajustes (engrenagem) e marque "Abrir ao iniciar sessão".

### Desinstalar

Desmarque "Abrir ao iniciar sessão" nos Ajustes do painel, clique em "Sair" e rode:

```bash
rm -rf /Applications/RAMpage.app ~/Library/Application\ Support/RAMpage
```

## Gráficos, cores e atualização

Clique na engrenagem no rodapé do painel para abrir os **Ajustes**. Em **Gráficos na barra**, marque os gráficos que quer ver (pelo menos um). Em Macs sem bateria, Energia fica indisponível.

Ao lado de cada gráfico há duas bolinhas, a cor do **texto** e a do **gráfico**. Toque numa delas para escolher:

- **Automático:** o texto segue o tema da barra. Cada gráfico tem sua cor (CPU azul, disco roxo, energia laranja, rede ciano), e o da memória segue a pressão de memória do sistema.
- **Por uso:** verde até 50%, amarelo perto de 70%, vermelho a partir de 90%. No gráfico, cada pico fica com a cor da sua altura. Em disco, energia e rede, o "100%" é uma referência fixa: 200 MB/s, 20 W e 10 MB/s.
- **Cores prontas** ou **outra cor** pela janela de cores do macOS.

Na mesma tela, **Atualizar a cada** escolhe de quanto em quanto tempo o RAMpage lê CPU e memória: 1, 2 ou 3 segundos. Com 3 s ele gasta cerca de um terço da CPU, e a animação continua suave porque o gráfico anda mais devagar.

As escolhas ficam em `~/Library/Application Support/RAMpage/preferences.json`. Também dá para editar esse arquivo direto; ao salvar, a barra muda em até 1 segundo.

```json
{
  "bar": ["cpu", "mem", "disk", "power", "net"],
  "cpu_color": "auto",
  "graphic_cpu_color": "auto",
  "mem_color": "auto",
  "graphic_mem_color": "pressure",
  "disk_color": "auto",
  "graphic_disk_color": "auto",
  "power_color": "auto",
  "graphic_power_color": "auto",
  "net_color": "auto",
  "graphic_net_color": "auto",
  "label": "text",
  "interval": 1
}
```

| Chave | O que pinta | Valores |
|---|---|---|
| `bar` | gráficos na barra, nesta ordem | lista com `"cpu"`, `"mem"`, `"disk"`, `"power"`, `"net"` |
| `<gráfico>_color` | rótulo e valor na barra | `"auto"`, `"usage"` ou cor |
| `graphic_<gráfico>_color` | gráfico | `"auto"`, `"usage"` ou cor (na memória, o automático é `"pressure"`) |
| `label` | rótulo acima do valor | `"text"` (CPU, MEM, DISK, PWR, NET) ou `"icon"` |
| `interval` | segundos entre leituras | `1`, `2` ou `3` (número, sem aspas) |

Cores em hexadecimal: `"#FFD60A"`, `"#FFF"` ou com transparência `"#FFFFFF99"`. Um valor inválido aparece como aviso no painel e o padrão é usado no lugar.

## Desenvolvimento

```bash
git clone https://github.com/ClaudioJrCode/rampage.git
cd rampage
./build.sh           # gera build/RAMpage.app
./build.sh install   # e copia para /Applications
swift tools/make_icon.swift   # redesenha o ícone (Resources/AppIcon.icns)
swift test           # testes unitários (Swift Testing; bastam as Command Line Tools)
```

Os dados vêm direto do kernel (`host_statistics`, `sysctl`), com o mesmo critério de "Memória usada" do Monitor de Atividade. Os gráficos são desenhados com Core Graphics, sem Swift Charts, para gastar pouca CPU.

Para conferir o visual sem abrir o app, `build/RAMpage.app/Contents/MacOS/RAMpage --snapshot pasta/` grava imagens da barra e do painel em tema claro e escuro.

### CI

A cada push e pull request, o GitHub Actions roda num Mac (`macos-15`): confere as traduções, roda `swift test`, monta o app e confere o pacote (ícone, idiomas, assinatura), abre o app no modo `--snapshot` com todos os gráficos ligados e instala pelo `install.sh` com o código do commit. As imagens geradas ficam como artefato da execução. Veja `.github/workflows/ci.yml`.

### Idiomas

Os textos ficam em `Resources/<idioma>.lproj/Localizable.strings`. A chave é a frase em português usada no código com `L("…")`. Para um idioma novo, copie a pasta `pt-BR.lproj`, traduza os valores e adicione o código do idioma em `CFBundleLocalizations` no `Resources/Info.plist`. O `build.sh` roda `tools/check_localizations.py`, que falha se faltar alguma frase.

## Licença

[MIT](LICENSE)
