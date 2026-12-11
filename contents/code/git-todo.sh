#!/bin/sh
set -eu

ACTION="${1:-}"
RAW_DIR="${2:-}"

expand_dir() {
    p=$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's:/*$::')

    if [ -z "$p" ]; then
        printf '%s' ""
    elif [ "$p" = "~" ]; then
        printf '%s' "$HOME"
    else
        case "$p" in
            "~/"*)
                rest=${p#"~/"}
                printf '%s/%s' "$HOME" "$rest"
                ;;
            *)
                printf '%s' "$p"
                ;;
        esac
    fi
}

REGISTRY_DIR="$HOME/.local/share/org.example.gittodo"
REGISTRY_FILE="$REGISTRY_DIR/lists.json"

case "$ACTION" in
    load_registry)
        mkdir -p "$REGISTRY_DIR"
        if [ ! -f "$REGISTRY_FILE" ]; then
            printf '{"activeId":"","lists":[]}\n' > "$REGISTRY_FILE"
        fi
        cat "$REGISTRY_FILE"
        ;;

    save_registry)
        PAYLOAD="${3:-}"
        mkdir -p "$REGISTRY_DIR"
        printf '%s' "$PAYLOAD" > "$REGISTRY_FILE"
        ;;

    create_repo)
        DIR=$(expand_dir "$RAW_DIR")
        [ -n "$DIR" ] || { echo "Missing directory" >&2; exit 2; }
        mkdir -p "$DIR"
        cd "$DIR"
        if [ ! -d .git ]; then
            git init -b main >/dev/null 2>&1 || git init >/dev/null 2>&1
        fi
        if [ ! -f todos.json ]; then
            printf '{"version":1,"items":[]}\n' > todos.json
        fi
        git add todos.json
        if ! git diff --cached --quiet; then
            git commit -m "Initialize todo list" >/dev/null 2>&1 || true
        fi
        pwd -P
        ;;

    import_repo)
        DIR=$(expand_dir "$RAW_DIR")
        [ -n "$DIR" ] || { echo "Missing directory" >&2; exit 2; }
        [ -d "$DIR" ] || { echo "Directory does not exist: [$DIR]" >&2; exit 2; }
        git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
            echo "Not a Git repository: [$DIR]" >&2
            exit 3
        }
        if [ ! -f "$DIR/todos.json" ]; then
            printf '{"version":1,"items":[]}\n' > "$DIR/todos.json"
        fi
        cd "$DIR" && pwd -P
        ;;

    load_todos)
        DIR=$(expand_dir "$RAW_DIR")
        [ -d "$DIR" ] || { echo "Directory missing: [$DIR]" >&2; exit 2; }
        if [ ! -f "$DIR/todos.json" ]; then
            printf '{"version":1,"items":[]}\n' > "$DIR/todos.json"
        fi
        HAS_REMOTE=0
        if [ -n "$(git -C "$DIR" remote 2>/dev/null || true)" ]; then
            HAS_REMOTE=1
        fi
        printf 'REMOTE=%s\n---JSON---\n' "$HAS_REMOTE"
        cat "$DIR/todos.json"
        ;;

    save_todos)
        PAYLOAD="${3:-}"
        DIR=$(expand_dir "$RAW_DIR")
        mkdir -p "$DIR"
        printf '%s' "$PAYLOAD" > "$DIR/todos.json"
        ;;

    sync_todos)
        DIR=$(expand_dir "$RAW_DIR")
        cd "$DIR"
        git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
            echo "Not a Git repository: [$DIR]" >&2
            exit 3
        }
        if [ ! -f todos.json ]; then
            printf '{"version":1,"items":[]}\n' > todos.json
        fi
        git add todos.json
        if ! git diff --cached --quiet; then
            stamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)
            git commit -m "Sync todos: $stamp" >/dev/null
        fi
        REMOTE=$(git remote | head -n 1 || true)
        BRANCH=$(git symbolic-ref --short HEAD 2>/dev/null || echo main)
        if [ -n "$REMOTE" ]; then
            git pull --rebase --autostash "$REMOTE" "$BRANCH"
            git push -u "$REMOTE" "$BRANCH"
            printf 'SYNCED=1\n---JSON---\n'
        else
            printf 'SYNCED=0\n---JSON---\n'
        fi
        cat todos.json
        ;;

    *)
        echo "Unknown action: $ACTION" >&2
        exit 1
        ;;
esac
