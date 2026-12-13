# Optional image signing key

Leave this folder as it is unless you want signed updates.

To turn signing on:

1. On any Linux PC with cosign: `COSIGN_PASSWORD="" cosign generate-key-pair`
2. Add the contents of `cosign.key` as a repository secret named `SIGNING_SECRET`
   (GitHub: Settings > Secrets and variables > Actions > New repository secret).
3. Put `cosign.pub` in this folder and commit it. **Never commit `cosign.key`.**

The build stops with an error if `cosign.pub` is here but the secret is missing,
because an unsigned image with a signing policy would block every update.
