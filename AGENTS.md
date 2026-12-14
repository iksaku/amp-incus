# Amp on Incus

- `amp-orb-provider.service` runs an installed copy of `dispatch.sh`. Editing the checkout does not update the live provider. Keep deployment separate from tests.
- Use `incus --project amp-orbs` for orb resources and `--project default` for the shared bridge and ACLs. Never switch the active project. `-p` selects profiles on `incus init`.
- Amp sends `spawn` for both creation and resume. Preserve the per-orb lock and reuse stopped containers. Only `delete` should discard files.
- Keep Docker inside the unprivileged OCI container. Start it as root before running `amp orb bootstrap` as `user`. Pass `ORB_TOKEN` over stdin, never in arguments, logs or Incus config.
- Run `bash -n dispatch.sh`. For lifecycle changes, use a disposable thread: check `docker info`, write a file, pause and resume, verify both Docker and the file, then delete the orb and confirm it disappeared.
