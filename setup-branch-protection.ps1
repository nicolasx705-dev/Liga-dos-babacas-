<# ============================================
# CONFIGURA BRANCH PROTECTION NO GITHUB (PowerShell)
# Rode no PowerShell como Administrador
# ============================================ #>

$REPO = "nicolasx705-dev/Liga-dos-babacas-"
$BRANCH = "master"

Write-Host "🔒 Configurando branch protection para $REPO:$BRANCH..." -ForegroundColor Cyan

# 1. Branch Protection Rules
$protection = @{
    required_status_checks = @{ strict = $true; contexts = @("claude-review") }
    enforce_admins = $true
    required_pull_request_reviews = @{
        required_approving_review_count = 1
        dismiss_stale_reviews = $true
        require_code_owner_reviews = $true
    }
    restrictions = @{ users = @("nicolasx705-dev") }
    allow_force_pushes = $false
    allow_deletions = $false
} | ConvertTo-Json -Depth 5

gh api "repos/$REPO/branches/$BRANCH/protection" -X PUT --input - <<< $protection
Write-Host "✅ Branch protection aplicada" -ForegroundColor Green

# 2. CODEOWNERS
if (-not (Test-Path ".github/CODEOWNERS")) {
    "* @nicolasx705-dev" | Out-File -Encoding utf8 .github/CODEOWNERS
    git add .github/CODEOWNERS
    git commit -m "chore: add CODEOWNERS"
    git push
    Write-Host "✅ CODEOWNERS criado e pushado" -ForegroundColor Green
} else {
    Write-Host "✅ CODEOWNERS já existe" -ForegroundColor Green
}

# 3. Secret scanning + Dependabot
$security = @{
    security_and_analysis = @{
        secret_scanning = @{ status = "enabled" }
        secret_scanning_push_protection = @{ status = "enabled" }
        dependabot_security_updates = @{ status = "enabled" }
    }
} | ConvertTo-Json -Depth 5

gh api "repos/$REPO" -X PATCH --input - <<< $security
Write-Host "✅ Secret scanning + Dependabot habilitados" -ForegroundColor Green

Write-Host ""
Write-Host "🎉 PRONTO! Fluxo agora:" -ForegroundColor Yellow
Write-Host "  1. git checkout -b feature/x"
Write-Host "  2. ...edita código..."
Write-Host "  3. git push -u origin feature/x"
Write-Host "  4. gh pr create  (abre PR)"
Write-Host "  5. CI roda → Claude review comenta inline"
Write-Host "  6. Você aprova → Merge (só você pode)"
Write-Host ""
Write-Host "⚠️  Ainda precisa:" -ForegroundColor Red
Write-Host "  - GitHub Settings → Secrets → Actions → New secret: ANTHROPIC_API_KEY"
Write-Host "  - Colar sua key do Claude (sk-ant-...)"