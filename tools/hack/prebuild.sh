#!/bin/bash
set -e

WORK_DIR=`cd $(dirname "$0")/../..;pwd`

cd $WORK_DIR

mkdir -p external/package

envoy_repos=("go-control-plane" "envoy")

for repo in ${envoy_repos[@]}; do
    if [ -e external/$repo ];then
        continue
    fi
    cp -RP envoy/$repo  external/$repo
    cd external/$repo
    echo "gitdir: /parent/.git/modules/envoy/$repo" > .git
    cd $WORK_DIR
done

istio_repos=("api" "client-go" "pkg" "istio" "proxy")

for repo in ${istio_repos[@]}; do
    if [ -e external/$repo ];then
        continue
    fi
    cp -RP istio/$repo external/$repo
    cd external/$repo
    echo "gitdir: /parent/.git/modules/istio/$repo" > .git
    cd $WORK_DIR
done

TARGET_FILE="external/istio/pilot/pkg/model/extensions.go"

if [ -f "$TARGET_FILE" ]; then
    echo "Patching $TARGET_FILE..."

    # 幂等检查：如果新逻辑已存在，直接跳过
    if ! grep -qE "^[[:space:]]*wasmConfig\.FailurePolicy = wasmextensions\.FailurePolicy_FAIL_RELOAD" "$TARGET_FILE"; then
        # 先删除旧的 FailOpen 赋值行（如果有），再在 return wasmConfig 前插入新逻辑
        awk '
        /^[[:space:]]*wasmConfig\.FailOpen = plugin\.FailStrategy == extensions\.FailStrategy_FAIL_OPEN/ { next }
        /^[[:space:]]*return wasmConfig/ {
            print "\tif plugin.FailStrategy == extensions.FailStrategy_FAIL_RELOAD {"
            print "\t\twasmConfig.FailurePolicy = wasmextensions.FailurePolicy_FAIL_RELOAD"
            print "\t} else {"
            print "\t\twasmConfig.FailOpen = plugin.FailStrategy == extensions.FailStrategy_FAIL_OPEN"
            print "\t}"
            print ""
        }
        { print }
        ' "$TARGET_FILE" > "${TARGET_FILE}.tmp" && mv "${TARGET_FILE}.tmp" "$TARGET_FILE"

        echo "Successfully patched $TARGET_FILE."

        echo "==================== [File Content: $TARGET_FILE] ===================="
        cat "$TARGET_FILE"
        echo "======================================================================"
    else
        echo "Patch already exists in $TARGET_FILE, skipping."
    fi
else
    echo "Warning: $TARGET_FILE not found!"
fi

gofmt -w "$TARGET_FILE"
# Update root go.mod after all external dependencies are ready
go mod tidy
