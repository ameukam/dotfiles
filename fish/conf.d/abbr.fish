status is-interactive; or return

abbr -a n   nvim
abbr -a vim nvim
abbr -a vi  nvim
abbr -a py  python3

if command -sq bat; abbr -a cat bat; end
if command -sq eza
    abbr -a ls  'eza --icons --group-directories-first'
    abbr -a ll  'eza -l --icons --git --group-directories-first'
    abbr -a llt 'eza -T --icons --git --group-directories-first'
end

# Git (1586x)
abbr -a gs  'git status -sb'
abbr -a gp  'git push -u origin HEAD'
abbr -a gup 'git up'
abbr -a gsw 'git switch'
abbr -a grs 'git restore --staged'
abbr -a gwl 'git worktree list'

# Go (294x)
if command -sq go
    abbr -a gt   'go test -v ./...'
    abbr -a gr   'go run'
    abbr -a gb   'go build'
    abbr -a gm   'go mod tidy'
    abbr -a gmw  'go mod why -m'
    abbr -a gmod 'go run golang.org/x/tools/gopls/internal/analysis/modernize/cmd/modernize@latest -fix ./...'
end

# Kubernetes & Infra (944x)
if command -sq kubectl
    abbr -a k    kubectl
    abbr -a kgp  'kubectl get pods'
    abbr -a kgpa 'kubectl get pods -A'
    abbr -a kgn  'kubectl get nodes'
    abbr -a kgs  'kubectl get svc'
    abbr -a kgd  'kubectl get deploy'
    abbr -a kga  'kubectl get all'
    abbr -a kl   'kubectl logs -f'
    abbr -a kd   'kubectl describe'
    abbr -a ke   'kubectl edit'
    abbr -a kex  'kubectl explain'
    abbr -a kar  'kubectl api-resources'
    abbr -a kcv  'kubectl config view'
    if command -sq kubie
        abbr -a kx 'kubie ctx'
        abbr -a kn 'kubie ns'
    else
        abbr -a kx kubectx
        abbr -a kn kubens
    end
end
if command -sq stern
    abbr -a kst 'stern --tail=50 --timestamps=short --max-log-requests=10'
end
if command -sq terraform
    abbr -a tf  terraform
    abbr -a tfi 'terraform init'
    abbr -a tfp 'terraform plan'
    abbr -a tfa 'terraform apply'
end
if command -sq docker
    abbr -a d   docker
    abbr -a dc  'docker compose'
    abbr -a dps 'docker ps'
    abbr -a di  'docker images'
end
if command -sq uv
    abbr -a venv 'uv venv && source .venv/bin/activate.fish'
    abbr -a uvr  'uv run'
    abbr -a uva  'uv add'
    abbr -a uvs  'uv sync'
    abbr -a uvp  'uv pip'
end
if command -sq pnpm
    abbr -a pni 'pnpm install'
    abbr -a pna 'pnpm add'
    abbr -a pnr 'pnpm run'
end

# Fast repo root jumps (67x $GOPATH/src)
abbr -a k8s  'cd $GOPATH/src/k8s.io/'
abbr -a sigs 'cd $GOPATH/src/sigs.k8s.io/'
