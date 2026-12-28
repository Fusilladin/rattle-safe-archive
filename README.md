# safe-archive

A small command-line program that moves files into a dated `_archive` folder beside them. It is written in [Rattle](https://github.com/anthropics/rattle), Anthropic's Rust-like language where a program can carry a proof, and it is proved never to ask Linux to delete or replace a file.

**This is a demo. Don't use it on files that matter.** Rattle is a research preview and isn't meant for production.

```console
$ safe-archive notes.txt list.txt --reason old-drafts
archived _archive/20261228-old-drafts/notes.txt
archived _archive/20261228-old-drafts/list.txt
$ safe-archive notes.txt --reason old-drafts     # a new notes.txt, same day, same reason
safe-archive: notes.txt: already in the archive, so it was left alone
$ safe-archive typo.txt --reason old-drafts
safe-archive: typo.txt: no such file
```

It exits with 0 if it moved every file, 1 if it stopped at one, and 2 for wrong arguments.

## What is proved

The promise is in [`specs/Lib.antt`](safe_archive/specs/Lib.antt) and in the contract of `main` in [`src/main.rt`](safe_archive/src/main.rt). For every run:

- **It only makes calls from a short list:** check whether something is there or is a link, make a folder, move a file, print, and read the clock. Deleting and opening files aren't on the list. This leaves out what Rattle's runtime does itself: starting, memory, exiting, and the message if the program panics.
- **It never replaces a file.** Every move uses `RENAME_NOREPLACE`, so Linux refuses it if the target exists.
- **Every move goes from `FOLDER/NAME` to `FOLDER/_archive/LABEL/NAME`.**
- **Exit code 0 is honest.** It means that exactly the files you named were moved, in that order.

## What is not proved

- **Which files were moved when it fails.** The exact list is proved only for exit code 0. Tests cover this.
- **That the label is today's date and your reason, and that the messages are right.** Tests cover this.
- **That it refuses an `_archive` folder that is a link.** Tests cover this. Another program could still swap in a link between the check and the move.
- **Where it makes folders.** Tests cover this.
- **That it finishes, or never panics.**
- **What ends up on the disk.** The proof is about what the program asks Linux to do.
- **Rattle itself.** See its [threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md).

The date is UTC. It won't move a file to an archive on another drive, since that would need a copy and a delete.

## The bug that the proof missed

An earlier version of the promise said that a file goes to `FOLDER/_archive/LABEL/NAME`, but not what `FOLDER` may be. A reviewer changed one character, so that the program cut paths at `.` instead of `/`. It then moved `notes.txt` to `notes._archive/20261228-r/txt`, and the proof still passed, because `notes.` counted as a folder. Now a folder has to be empty or end with `/`.

A proof only covers what its contract says. So [`mutants.sh`](safe_archive/mutants.sh) breaks the program on purpose, in two ways:

- **10 copies must be refused by the proof.** They delete a file, replace one, open one for writing, move it elsewhere, cut its name at a dot, claim success after a failure, and so on.
- **3 copies are proved, and must fail the tests.** They show the gaps above: one moves a file that nobody named, one makes a stray folder, and one follows a link.

## Check it yourself

You need x86-64 Linux with AVX2, 16 GiB of memory, about 10 GB of disk, `git`, `python3` and [bubblewrap](https://github.com/containers/bubblewrap). You also need the Rattle compiler, and **building that takes 4 to 6 hours, 32 GiB of memory and more disk.**

1. Get this repository, and Rattle beside it at the version that this was written for:

   ```sh
   git clone https://github.com/Fusilladin/rattle-safe-archive
   git clone https://github.com/anthropics/rattle
   git -C rattle checkout 3237c1496bb7566637d2bacf51c67d8c984d4e56
   ```

2. Build the compiler, as described in [Rattle's README](https://github.com/anthropics/rattle/blob/main/rattle/README.md#building-from-source). The result has to be `rattle/rattle/build/rattle`.

3. Run everything:

   ```sh
   cd rattle-safe-archive
   ./check.sh
   ```

   It proves Rattle's standard library (once, several minutes), proves the archiver, runs the tests, and tries the broken copies. If Rattle is somewhere else, set `RATTLE` to its folder. `THREADS=4 ./check.sh` uses fewer cores.

The proved program is then at `.work/checked/safe_archive/safe_archive`. Everything runs with no network and with `/home` and `/root` hidden, and the tests only touch files that they make themselves. Bazel isn't needed. Some systems, such as recent Ubuntu versions, may block bubblewrap until you allow it.

After a change, `tools/sandbox.sh tools/build.sh trial safe_archive` is a quicker check, but only `prove` gives a verdict.

## Layout

| Path | What it is |
|---|---|
| `safe_archive/src/main.rt` | The program |
| `safe_archive/specs/Lib.antt` | What it promises. Start here |
| `safe_archive/proofs/` | The proofs. `Refutations.antt` shows that the promise rules things out |
| `safe_archive/test.sh` | Behaviour tests, on the proved program |
| `safe_archive/mutants.sh` | The broken copies |
| `tools/` | The build script and the sandbox |

## How it was made

The program, proofs and tests were written with Claude, and reviewed by separate Claude sessions that tried to break them. This isn't an Anthropic project.

## License

[Apache 2.0](LICENSE), the same as Rattle. A few parts are adapted from Rattle, as [NOTICE](NOTICE) says.
