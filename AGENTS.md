# Diretrizes de Desenvolvimento e Agentes - DSM Conecta

## 1. Padrões de Commit
Utilizamos **Conventional Commits** (ex: `feat:`, `fix:`, `chore:`, `docs:`, `test:`).
A verificação final é feita na pipeline de Pull Request.

## 2. Test-Driven Development (TDD)
É mandatório seguir o fluxo Red-Green-Refactor. 
- Escreva o teste que falha.
- Escreva a implementação mínima.
- Refatore se necessário.
A meta é manter a cobertura do backend superior a 70%.

## 3. Gestão de Dependências Python
O projeto utiliza **uv** no formato de **Workspaces**. 
Para adicionar dependências mútuas (ex: `gateway` dependendo de `schemas`), utilize a configuração nativa do workspace.

## 4. Revisões de Código (PRs)
Pull Requests direcionados à branch `main` exigem revisão aprovada por um integrante de outra equipe.

## 5. Comentários no Código
Comentários que apenas narram o código ou que são redundantes/óbvios são estritamente proibidos. O código não deve ser usado como repositório de documentação. Comentários só devem existir para registrar contextos não triviais, decisões arquiteturais ou detalhes pouco claros e relevantes para quem lê o código.

## 6. Gestão de Ambiente Flutter
Para qualquer comando ou execução relacionada ao projeto Flutter (`apps/client`), deve-se utilizar **fvm** ao invés de `flutter` diretamente (ex: `fvm flutter test`, `fvm flutter pub get`, `fvm dart`).

## 7. Design System e Padrões de UI Flutter (`apps/client`)
Toda interface construída no cliente Flutter deve obedecer estritamente ao Design System institucional documentado em `docs/design-system.md` e implementado em `apps/client/lib/core/design_system/`:
- **Proibição de estilos hardcoded:** é estritamente proibido declarar cores literais (`Colors.*`, `Color(0xFF...)`) ou `TextStyle` isolado (`TextStyle(fontSize: ...)`) fora de `apps/client/lib/core/design_system/`.
- **Consumo centralizado obrigatório:** utilize exclusivamente `Theme.of(context)` (`colorScheme`, `textTheme`), `context.customColors` (`AppCustomColors`), tokens de geometria (`AppSpacing`, `AppRadius`, `AppElevation`) e componentes `Ds*` (`DsButton`, `DsCard`, `DsTextField`, `DsBadge`, `DsChip`, `DsAppBar`).
- **Interatividade e acessibilidade multiplataforma (`RNF01`, `RNF19`):** todo elemento clicável deve tratar explicitamente estados de hover, foco por teclado e cursor de ponteiro (`SystemMouseCursors.click`), preservar contraste WCAG 2.1 AA nos modos claro e escuro e suportar `TextScaler` sem overflow.


