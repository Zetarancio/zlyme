#!/bin/sh
# The Docker workflow publishes a mutable tag. Hosted Builds pull one digest.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
docker=$ROOT/.github/workflows/docker-image.yml
stage=$ROOT/.github/workflows/build-stage.yml
build=$ROOT/.github/workflows/build.yml
pull=$ROOT/scripts/ci/pull-approved-build-container.sh
digest=$ROOT/scripts/ci/build-container.digest
approved=$(sed -e 's/[[:space:]]//g' -e '/^$/d' "$digest")
lines=$(printf '%s\n' "$approved" | grep -c .)
test "$lines" -eq 1
printf '%s\n' "$approved" | grep -Eq '^sha256:[0-9a-f]{64}$'

grep -q 'GITHUB_REPOSITORY_OWNER: ${{ github.repository_owner }}' "$docker"
grep -q 'owner="${GITHUB_REPOSITORY_OWNER,,}"' "$docker"
grep -q 'img="ghcr.io/${owner}/zlyme-build:latest"' "$docker"
grep -q 'username: ${{ github.actor }}' "$docker"
if grep -q 'ghcr.io/${{ github.repository_owner }}' "$docker"; then
	echo "raw owner in GHCR image reference: $docker" >&2
	exit 1
fi
grep -q 'id=$(sha256sum Dockerfile | awk '"'"'{print $1}'"'"')' "$docker"
grep -q 'docker build --label "zlyme.dockerfile=${id}"' "$docker"
grep -q 'index .Config.Labels "zlyme.dockerfile"' "$docker"
grep -q 'test "$have" = "$id"' "$docker"
grep -q 'sha256sum "${REPO}/Dockerfile"' "$ROOT/build.sh"
grep -q -- '--label "zlyme.dockerfile=${id}"' "$ROOT/build.sh"

grep -q 'build-container.digest' "$pull"
grep -F -q "tr '[:upper:]' '[:lower:]'" "$pull"
grep -F -q 'test "$lines" -eq 1' "$pull"
grep -q 'ghcr.io/${owner}/zlyme-build@${digest}' "$pull"
grep -q 'docker pull "$img"' "$pull"
if grep -q 'docker build' "$pull" || grep -q ':latest' "$pull"; then
	echo "approved pull script has a tag or a local build" >&2
	exit 1
fi

for f in "$build" "$stage"; do
	grep -q 'GITHUB_REPOSITORY_OWNER: ${{ github.repository_owner }}' "$f"
	grep -q 'sh scripts/ci/pull-approved-build-container.sh' "$f"
	if grep -q 'zlyme-build:latest' "$f" || grep -q 'docker build -t zlyme-build' "$f"; then
		echo "hosted Build consumes an unpinned image: $f" >&2
		exit 1
	fi
	if grep -q 'ghcr.io/${{ github.repository_owner }}' "$f"; then
		echo "raw owner in GHCR image reference: $f" >&2
		exit 1
	fi
done

tmp=$(mktemp -d)
printf '#!/bin/sh\necho DOCKER-CALLED\nexit 0\n' > "$tmp/docker"
chmod 755 "$tmp/docker"
if GITHUB_REPOSITORY_OWNER='' PATH="$tmp:$PATH" sh "$pull"; then
	echo "empty owner was accepted" >&2
	rm -rf "$tmp"
	exit 1
fi
rm -rf "$tmp"

img=$(GITHUB_REPOSITORY_OWNER=Zetarancio bash -c 'owner="${GITHUB_REPOSITORY_OWNER,,}"; printf "%s\n" "ghcr.io/${owner}/zlyme-build:latest"')
test "$img" = "ghcr.io/zetarancio/zlyme-build:latest"

record=$(mktemp -d)
log=$record/log
cat > "$record/docker" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$log"
exit 0
EOF
chmod 755 "$record/docker"
: > "$log"
GITHUB_REPOSITORY_OWNER=Zetarancio PATH="$record:$PATH" sh "$pull"
grep -F -x -q "pull ghcr.io/zetarancio/zlyme-build@$approved" "$log"
grep -F -x -q "tag ghcr.io/zetarancio/zlyme-build@$approved zlyme-build" "$log"
if grep -q ':latest' "$log"; then
	echo "approved pull used a tag" >&2
	rm -rf "$record"
	exit 1
fi

fix=$(mktemp -d)
cp "$pull" "$fix/pull.sh"
other=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
printf '%s\n' "$other" > "$fix/build-container.digest"
flog=$fix/log
cat > "$fix/docker" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$flog"
exit 0
EOF
chmod 755 "$fix/docker"
: > "$flog"
GITHUB_REPOSITORY_OWNER=Zetarancio PATH="$fix:$PATH" sh "$fix/pull.sh"
grep -F -x -q "pull ghcr.io/zetarancio/zlyme-build@$other" "$flog"
grep -F -x -q "tag ghcr.io/zetarancio/zlyme-build@$other zlyme-build" "$flog"
if grep -q "$approved" "$flog" || grep -q ':latest' "$flog"; then
	echo "fixture did not follow its own digest" >&2
	rm -rf "$record" "$fix"
	exit 1
fi
printf '%s\n' latest > "$fix/build-container.digest"
: > "$flog"
if GITHUB_REPOSITORY_OWNER=Zetarancio PATH="$fix:$PATH" sh "$fix/pull.sh"; then
	echo "moving tag was accepted" >&2
	rm -rf "$record" "$fix"
	exit 1
fi
if [ -s "$flog" ]; then
	echo "moving tag reached docker" >&2
	rm -rf "$record" "$fix"
	exit 1
fi
printf '%s\n%s\n' "$approved" "$other" > "$fix/build-container.digest"
if GITHUB_REPOSITORY_OWNER=Zetarancio PATH="$fix:$PATH" sh "$fix/pull.sh"; then
	echo "two digests were accepted" >&2
	rm -rf "$record" "$fix"
	exit 1
fi
rm -rf "$record" "$fix"
echo "ci container image ok"
