#!/usr/bin/env bash
# ============================================
# CONFIGURA BRANCH PROTECTION NO GITHUB
# Rode ESTE SCRIPT no seu terminal (PowerShell/Git Bash)
# ============================================

# Requer: gh auth login (já feito uma vez)
# Requer: repo nicolasx705-dev/Liga-dos-babacas-

REPO="nicolasx705-dev/Liga-dos-babacas-"
BRANCH="master"

echo "🔒 Configurando branch protection para $REPO:$BRANCH..."

# 1. Branch Protection Rules
gh api "repos/$REPO/branches/$BRANCH/protection" \
  -X PUT \
  -f required_status_checks='{"strict":true,"contexts":["claude-review"]}' \
  -f enforce_admins=true \
  -f required_pull_request_reviews='{"required_approving_review_count":1,"dismiss_stale_reviews":true,"require_code_owner_reviews":true}' \
  -f restrictions='{"users":["nicolasx705-dev"]}' \
  -f allow_force_pushes=false \
  -f allow_deletions=false

echo "✅ Branch protection aplicada"

# 2. Verifica se CODEOWNERS existe
if [ -f .github/CODEOWNERS ]; then
  echo "✅ CODEOWNERS já existe"
else
  echo "* @nicolasx705-dev" > .github/CODEOWNERS
  git add .github/CODEOWNERS
  git commit -m "chore: add CODEOWNERS"
  git push
  echo "✅ CODEOWNERS criado e pushado"
fi

# 3. Habilita secret scanning & dependabot (via API)
gh api "repos/$REPO" -X PATCH -f security_and_analysis='{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"},"dependabot_security_updates":{"status":"enabled"}}'

echo "✅ Secret scanning + Dependabot habilitados"

echo ""
echo "🎉 PRONTO! Fluxo agora:"
echo "  1. git checkout -b feature/x"
echo "  2. ...edita código..."
echo "  3. git push -u origin feature/x"
echo "  4. gh pr create  (abre PR)"
echo "  5. CI roda → Claude review comenta inline"
echo "  6. Você aprova → Merge (só você pode)"
echo ""
echo "⚠️  Ainda precisa:"
echo "  - GitHub Settings → Secrets → Actions → New secret: ANTHROPIC_API_KEY"
echo "  - Colar sua key do Claude (sk-ant-...)"