# Design System Institucional — DSM Conecta

Guia normativo de identidade visual, tokens e componentes reutilizáveis do cliente Flutter (`apps/client`) do projeto **DSM Conecta** (FATEC Zona Sul / Centro Paula Souza).

---

## 1. Princípios e Arquitetura

- **Identidade CPS / FATEC:** vermelho institucional carmim como cor primária, neutros grafite/chumbo equilibrados para o tema escuro, superfícies off-white no tema claro e acento teal tecnológico para o curso DSM.
- **Material Design 3 Theme-First:** toda a configuração vive em `apps/client/lib/core/design_system/` (`AppTheme.light()`, `AppTheme.dark()`, `ThemeExtension<AppCustomColors>` e componentes `Ds*`).
- **Multiplataforma (`RNF01`):** base única para Android, Web e Desktop, com estados completos de interação (`default`, `hover`, `focus`, `pressed`, `disabled`), cursor de ponteiro (`SystemMouseCursors.click`) e foco visível por teclado.
- **Acessibilidade WCAG 2.1 AA (`RNF19`):** contraste mínimo **4.5:1** para textos e **3.0:1** para elementos de interface, rótulos `Semantics` e suporte a `TextScaler` sem overflow.
- **Offline-first (`RF08`):** utiliza fonte nativa do sistema, sem downloads de tipografia em runtime.

Importação centralizada recomendada:

```dart
import 'package:client/core/design_system/design_system.dart';
```

---

## 2. Paleta de Cores (Hex / RGB / Contraste WCAG 2.1 AA)

### Tema Claro (`AppTheme.light()`)

| Token | Hex | RGB | Uso Principal | Contraste Verificado |
|---|---|---|---|---|
| `primary` | `#B20000` | `rgb(178, 0, 0)` | Ação principal / Vermelho CPS | `7.26:1` com `onPrimary`, `6.83:1` em `surface` |
| `onPrimary` | `#FFFFFF` | `rgb(255, 255, 255)` | Texto/ícone sobre `primary` | `7.26:1` |
| `primaryContainer` | `#FDE8E8` | `rgb(253, 232, 232)` | Destaque suave institucional | `10.75:1` com `onPrimaryContainer` |
| `onPrimaryContainer` | `#6E0000` | `rgb(110, 0, 0)` | Texto sobre `primaryContainer` | `10.75:1` |
| `secondary` | `#2B3440` | `rgb(43, 52, 64)` | Grafite institucional | `12.59:1` com `onSecondary` |
| `onSecondary` | `#FFFFFF` | `rgb(255, 255, 255)` | Texto sobre `secondary` | `12.59:1` |
| `secondaryContainer` | `#E2E8F0` | `rgb(226, 232, 240)` | Botões tonais / superfícies secundárias | `13.90:1` com `onSecondaryContainer` |
| `onSecondaryContainer` | `#161C24` | `rgb(22, 28, 36)` | Texto sobre `secondaryContainer` | `13.90:1` |
| `tertiary` | `#0F5C6E` | `rgb(15, 92, 110)` | Acento técnico DSM | `7.56:1` com `onTertiary` |
| `onTertiary` | `#FFFFFF` | `rgb(255, 255, 255)` | Texto sobre `tertiary` | `7.56:1` |
| `tertiaryContainer` | `#D6F0F5` | `rgb(214, 240, 245)` | Container de destaque técnico | `11.09:1` com `onTertiaryContainer` |
| `onTertiaryContainer` | `#063540` | `rgb(6, 53, 64)` | Texto sobre `tertiaryContainer` | `11.09:1` |
| `surface` | `#F7F8FA` | `rgb(247, 248, 250)` | Fundo principal (off-white) | `16.12:1` com `onSurface` |
| `surfaceContainerLowest` | `#FFFFFF` | `rgb(255, 255, 255)` | Cards, AppBar e diálogos | `17.13:1` com `onSurface` |
| `surfaceContainerLow` | `#F1F3F6` | `rgb(241, 243, 246)` | Hover de inputs e chips | `15.46:1` com `onSurface` |
| `surfaceContainer` | `#EAECEF` | `rgb(234, 236, 239)` | Containers neutros | `14.47:1` com `onSurface` |
| `surfaceContainerHigh` | `#E2E5EA` | `rgb(226, 229, 234)` | Trilhas de controles | `13.55:1` com `onSurface` |
| `onSurface` | `#181C20` | `rgb(24, 28, 32)` | Texto primário | `16.12:1` em `surface` |
| `onSurfaceVariant` | `#495057` | `rgb(73, 80, 87)` | Texto secundário e legendas | `7.69:1` em `surface` |
| `outline` | `#6C757D` | `rgb(108, 117, 125)` | Bordas de campos e botões outlined | `4.41:1` em `surface` (>= 3:1 UI) |
| `outlineVariant` | `#CBD2D9` | `rgb(203, 210, 217)` | Divisores e bordas sutis de cards | Decorativo/separador |
| `error` / `onError` | `#BA1A1A` / `#FFFFFF` | `rgb(186, 26, 26)` / `rgb(255, 255, 255)` | Erros e validações | `6.46:1` |
| `errorContainer` / `onErrorContainer` | `#FFDAD6` / `#690005` | `rgb(255, 218, 214)` / `rgb(105, 0, 5)` | Badges/alertas de erro | `10.14:1` |

#### Extensão `AppCustomColors` (Claro)

| Token | Hex | RGB | Contraste |
|---|---|---|---|
| `success` / `onSuccess` | `#146C2E` / `#FFFFFF` | `rgb(20, 108, 46)` / `rgb(255, 255, 255)` | `6.53:1` |
| `successContainer` / `onSuccessContainer` | `#DDF3E4` / `#0A3D19` | `rgb(221, 243, 228)` / `rgb(10, 61, 25)` | `10.63:1` |
| `warning` / `onWarning` | `#945600` / `#FFFFFF` | `rgb(148, 86, 0)` / `rgb(255, 255, 255)` | `5.85:1` |
| `warningContainer` / `onWarningContainer` | `#FFF1D6` / `#4D2B00` | `rgb(255, 241, 214)` / `rgb(77, 43, 0)` | `11.32:1` |
| `info` / `onInfo` | `#0B57A4` / `#FFFFFF` | `rgb(11, 87, 164)` / `rgb(255, 255, 255)` | `7.21:1` |
| `infoContainer` / `onInfoContainer` | `#DCEEFF` / `#06315E` | `rgb(220, 238, 255)` / `rgb(6, 49, 94)` | `11.01:1` |
| `neutral` / `onNeutral` | `#525B66` / `#FFFFFF` | `rgb(82, 91, 102)` / `rgb(255, 255, 255)` | `6.89:1` |
| `neutralContainer` / `onNeutralContainer` | `#E6E9ED` / `#232930` | `rgb(230, 233, 237)` / `rgb(35, 41, 48)` | `12.05:1` |
| `brandAccent` | `#B20000` | `rgb(178, 0, 0)` | `6.83:1` em `surface` |
| `focusRing` | `#0F5C6E` | `rgb(15, 92, 110)` | `7.12:1` em `surface` |

### Tema Escuro (`AppTheme.dark()`)

| Token | Hex | RGB | Contraste Verificado |
|---|---|---|---|
| `primary` / `onPrimary` | `#FF8A80` / `#5C0000` | `rgb(255, 138, 128)` / `rgb(92, 0, 0)` | `6.32:1` (`7.96:1` em `surface`) |
| `primaryContainer` / `onPrimaryContainer` | `#8C0000` / `#FFECEB` | `rgb(140, 0, 0)` / `rgb(255, 236, 235)` | `8.72:1` |
| `secondary` / `onSecondary` | `#B8C4D4` / `#1D2630` | `rgb(184, 196, 212)` / `rgb(29, 38, 48)` | `8.66:1` |
| `secondaryContainer` / `onSecondaryContainer` | `#34404E` / `#E4ECF5` | `rgb(52, 64, 78)` / `rgb(228, 236, 245)` | `8.85:1` |
| `tertiary` / `onTertiary` | `#7CD4E6` / `#003642` | `rgb(124, 212, 230)` / `rgb(0, 54, 66)` | `7.73:1` |
| `tertiaryContainer` / `onTertiaryContainer` | `#0A4B5A` / `#D6F3F9` | `rgb(10, 75, 90)` / `rgb(214, 243, 249)` | `8.33:1` |
| `surface` | `#12161A` | `rgb(18, 22, 26)` | `16.18:1` com `onSurface` |
| `surfaceContainerLowest` | `#0D1013` | `rgb(13, 16, 19)` | `16.98:1` com `onSurface` |
| `surfaceContainerLow` | `#181D23` | `rgb(24, 29, 35)` | `14.95:1` com `onSurface` |
| `surfaceContainer` | `#1E242B` | `rgb(30, 36, 43)` | `13.92:1` com `onSurface` |
| `surfaceContainerHigh` | `#262E37` | `rgb(38, 46, 55)` | `12.17:1` com `onSurface` |
| `onSurface` / `onSurfaceVariant` | `#EFF2F5` / `#B6C0CC` | `rgb(239, 242, 245)` / `rgb(182, 192, 204)` | `16.18:1` / `9.87:1` em `surface` |
| `outline` / `outlineVariant` | `#8C97A4` / `#3B444F` | `rgb(140, 151, 164)` / `rgb(59, 68, 79)` | `6.13:1` em `surface` |
| `error` / `onError` | `#FFB4AB` / `#690005` | `rgb(255, 180, 171)` / `rgb(105, 0, 5)` | `7.72:1` |
| `errorContainer` / `onErrorContainer` | `#93000A` / `#FFDAD6` | `rgb(147, 0, 10)` / `rgb(255, 218, 214)` | `7.24:1` |

#### Extensão `AppCustomColors` (Escuro)

| Token | Hex | RGB | Contraste |
|---|---|---|---|
| `success` / `onSuccess` | `#6DD58C` / `#003915` | `rgb(109, 213, 140)` / `rgb(0, 57, 21)` | `7.23:1` |
| `successContainer` / `onSuccessContainer` | `#0F5223` / `#DDF3E4` | `rgb(15, 82, 35)` / `rgb(221, 243, 228)` | `8.00:1` |
| `warning` / `onWarning` | `#FFB951` / `#452600` | `rgb(255, 185, 81)` / `rgb(69, 38, 0)` | `8.04:1` |
| `warningContainer` / `onWarningContainer` | `#663B00` / `#FFF1D6` | `rgb(102, 59, 0)` / `rgb(255, 241, 214)` | `8.58:1` |
| `info` / `onInfo` | `#8EC5FF` / `#003060` | `rgb(142, 197, 255)` / `rgb(0, 48, 96)` | `7.28:1` |
| `infoContainer` / `onInfoContainer` | `#084480` / `#DCEEFF` | `rgb(8, 68, 128)` / `rgb(220, 238, 255)` | `8.24:1` |
| `neutral` / `onNeutral` | `#ADB7C2` / `#1E242B` | `rgb(173, 183, 194)` / `rgb(30, 36, 43)` | `7.69:1` |
| `neutralContainer` / `onNeutralContainer` | `#343D47` / `#E6EBF0` | `rgb(52, 61, 71)` / `rgb(230, 235, 240)` | `9.19:1` |
| `brandAccent` | `#FF5252` | `rgb(255, 82, 82)` | `5.70:1` em `surface` |
| `focusRing` | `#7CD4E6` | `rgb(124, 212, 230)` | `10.75:1` em `surface` |

---

## 3. Tokens de Espaçamento, Bordas, Elevação e Tipografia

### Espaçamento (`AppSpacing` — Grade 4px/8px)

| Token | Valor | Uso típico |
|---|---|---|
| `AppSpacing.xs` | `4px` | Espaço mínimo entre ícone e label ou linhas compactas |
| `AppSpacing.sm` | `8px` | Gap entre chips, botões em `Wrap` e subtítulos |
| `AppSpacing.md` | `16px` | Padding padrão de páginas (`pagePadding`) e cards (`cardPadding`) |
| `AppSpacing.lg` | `24px` | Separação entre seções |
| `AppSpacing.xl` | `32px` | Respiro de cabeçalhos ou rodapés |
| `AppSpacing.xxl` | `48px` | Áreas de destaque e espaçamento amplo em desktop |

### Raios de Borda (`AppRadius`)
- `none (0)`, `xs (4)`, `sm (8)`, `md (12)` (cards, botões, inputs), `lg (16)` (diálogos), `xl (24)`, `full (999)` (badges e chips).

### Elevação (`AppElevation`)
- `level0 (0)`, `level1 (1)` (cards em repouso), `level2 (3)` (cards interativos em hover), `level3 (6)`, `level4 (8)`.

### Tipografia (`AppTypography`)
Escala completa M3 usando fonte nativa do sistema (`displayLarge: 36` → `labelSmall: 11`), sempre consumida via `Theme.of(context).textTheme.*` para respeitar `TextScaler`.

---

## 4. Biblioteca de Componentes (`Ds*`)

- **`DsButton`**: variantes `primary`, `secondary` (tonal), `outlined` e `text`; tamanhos `small`, `medium` e `large`; suporte a `icon`, `isLoading`, `isExpanded`, `statesController`, `semanticLabel`, cursor de ponteiro e anel de foco externo (`focusRing`).
- **`DsCard`**:
  - Construtor base `DsCard(child: ...)` para blocos genéricos.
  - Factories semânticas: `DsCard.institutional(...)`, `DsCard.subject(...)` (faixa superior institucional + badges de código/semestre/carga horária) e `DsCard.project(...)` (área de mídia + chips de tecnologias + rodapé).
  - Quando `onTap != null`, eleva de `level1` para `level2` em hover, exibe `focusRing` no foco por teclado e aplica `SystemMouseCursors.click`.
- **`DsTextField`**: envolve `TextFormField` com tema de foco (`focusRing`), hover, erro e estado desabilitado.
- **`DsBadge`**: pílula semântica nos tons `primary`, `success`, `warning`, `info`, `error`, `neutral` com suporte a ícone e `semanticLabel`.
- **`DsChip`**: chip informativo (`Chip`), de ação (`ActionChip`) ou selecionável (`FilterChip`) com borda de foco e hover.
- **`DsAppBar`**: cabeçalho institucional com faixa de `3px` em `brandAccent` e integração opcional do `MqttStatusIcon` (`showConnectivityIndicator: true`).

### Alternância e Persistência de Tema
Gerenciada por `themeModeProvider` (`ThemeModeNotifier`) com persistência em `SharedPreferences` na chave `'app_theme_mode'`. Em `SettingsScreen`, a seção **Aparência** permite escolher `Sistema`, `Claro` ou `Escuro`.

### Catálogo Visual (Showroom)
`DesignSystemGalleryScreen` exibe toda a paleta, tipografia, botões em todos os estados, cards, inputs, badges e chips com alternância Light/Dark ao vivo. Em modo debug (`kDebugMode`), está acessível pelo ícone de paleta na `AppBar` da tela inicial.

---

## 5. Como Usar — Do's & Don'ts

### Faça (Do)
- Consuma cores sempre por `Theme.of(context).colorScheme.*` ou `context.customColors.*`.
- Consuma estilos tipográficos sempre por `Theme.of(context).textTheme.*` (ajustando cor com `.copyWith(color: ...)` quando necessário).
- Prefira os componentes `DsButton`, `DsCard`, `DsTextField`, `DsBadge`, `DsChip` e `DsAppBar`.
- Use `Wrap` e `Flexible`/`Expanded` em linhas com textos ou badges para garantir renderização sem overflow em `TextScaler.linear(2.0)`.
- Garanta `SystemMouseCursors.click`, feedback de hover e foco por teclado em qualquer elemento clicável customizado.

### Não Faça (Don't)
- **Nunca** use cores hardcoded fora de `lib/core/design_system/` (ex.: `Colors.red`, `Colors.deepPurple`, `Colors.grey`, `Color(0xFF...)`).
- **Nunca** crie `TextStyle(fontSize: ...)` isolado ignorando `Theme.of(context).textTheme`.
- **Nunca** use `GestureDetector` sem feedback visual de foco/hover/cursor para ações clicáveis (prefira `DsButton`, `DsCard(onTap: ...)` ou `InkWell`).
- **Nunca** hardcode espaçamentos mágicos quando houver um token em `AppSpacing` ou raio em `AppRadius`.
