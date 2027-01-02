# Security policy

Do not open a public issue for a security problem in a package. Report it
privately, with the name and the version of the package and the steps that show
the problem:

- GitHub: <https://github.com/kdeps/kdeps/security/advisories/new>
- Email: **security@kdeps.com**

The [security policy of kdeps](https://github.com/kdeps/kdeps/blob/main/SECURITY.md)
says when you get an answer.

Only the newest version of each package gets fixes. Older archives stay here,
because an install can name one, and they never change: a fix is a new version.

## What protects an install

- Each formula in [kdeps/registry](https://github.com/kdeps/registry) has the
  SHA-256 of its archive, and so has each asset in `assets/index.json`.
- CI compares these checksums with the files here, makes sure that the newest
  archive is a build of the source next to it, and refuses a change to a file
  that was published before.
- A package with an API listens on `127.0.0.1` only. To open it to a network,
  read its README first: some routes need no token on your own computer.
