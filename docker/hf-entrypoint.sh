#!/usr/bin/env bash
# hf-entrypoint.sh holds MODEL_DIR.

set -euo pipefail

# HF Inference Endpoints mounts the Hub model repository at /repository by default.
MODEL_DIR="${HF_MODEL_DIR:-/repository}"
CACHE_ROOT="${BASALT_DATA_DIR:-/tmp/basalt-data}"
mkdir -p "${CACHE_ROOT}"
export HOME="${CACHE_ROOT}"

# Resolve the target .basalt file from explicit env, --model arg, or /repository discovery.
MODEL_PATH="${BASALT_MODEL_PATH:-}"
HAS_MODEL_OR_CONFIG=false
for arg in "$@"; do
    case "${arg}" in
        --model|--model=*|--config|--config=*) HAS_MODEL_OR_CONFIG=true ;;
    esac
done

if [ "${HAS_MODEL_OR_CONFIG}" = false ]; then
    if [ -z "${MODEL_PATH}" ]; then
        if [ -n "${BASALT_MODEL_FILE:-}" ]; then
            MODEL_PATH="${MODEL_DIR}/${BASALT_MODEL_FILE}"
        else
            mapfile -t FOUND < <(find "${MODEL_DIR}" -maxdepth 2 -type f -name '*.basalt' | sort)
            if [ "${#FOUND[@]}" -eq 0 ]; then
                echo "[hf-entrypoint] error: no .basalt file found under ${MODEL_DIR}" >&2
                ls -la "${MODEL_DIR}" >&2 || true
                exit 2
            fi
            if [ "${#FOUND[@]}" -gt 1 ]; then
                echo "[hf-entrypoint] error: multiple .basalt files under ${MODEL_DIR}; set BASALT_MODEL_FILE:" >&2
                printf '  %s\n' "${FOUND[@]}" >&2
                exit 2
            fi
            MODEL_PATH="${FOUND[0]}"
        fi
    fi
    if [ ! -f "${MODEL_PATH}" ]; then
        echo "[hf-entrypoint] error: model file not found: ${MODEL_PATH}" >&2
        ls -la "${MODEL_DIR}" >&2 || true
        exit 2
    fi
fi

# Auto-migrate BASALTMF v1 packs into writable scratch when needed (Basalt requires v2).
if [ -n "${MODEL_PATH}" ] && [ -f "${MODEL_PATH}" ]; then
    PACK_VER=$(/opt/basalt/.venv/bin/python -c 'import struct,sys; b=open(sys.argv[1],"rb").read(12); print(struct.unpack("<I", b[8:12])[0] if b[:8]==b"BASALTMF" else 0)' "${MODEL_PATH}")
    if [ "${PACK_VER}" = "1" ]; then
        MIGRATED_PATH="${CACHE_ROOT}/$(basename "${MODEL_PATH%.basalt}").v2.basalt"
        if [ ! -f "${MIGRATED_PATH}" ]; then
            echo "[hf-entrypoint] migrating v1 pack ${MODEL_PATH} -> ${MIGRATED_PATH}" >&2
            df -h "${CACHE_ROOT}" >&2 || true
            /opt/basalt/.venv/bin/python /opt/basalt/tools/migrations/basalt_v1_to_v2.py "${MODEL_PATH}" "${MIGRATED_PATH}"
        fi
        MODEL_PATH="${MIGRATED_PATH}"
    fi
fi

PORT="${PORT:-8080}"
CMD=(basalt serve --host 0.0.0.0 --port "${PORT}" --allowed-host '*')
if [ "${HAS_MODEL_OR_CONFIG}" = false ]; then
    CMD+=(--model "${MODEL_PATH}")
fi

exec "${CMD[@]}" "$@"
