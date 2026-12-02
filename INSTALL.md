# Install RASP for Chezweb

1. Download the package for your operating system from
   https://github.com/FemtoEmacs/sbcl-rasp/releases/latest.
2. Unpack it into your home folder. This creates `~/sbcl-rasp`.
   On Windows, use `C:\Users\your-name\sbcl-rasp`.
   Keep the whole folder. The parser needs the programs and data in `rasp/`.
3. In Chezweb, type `M-x toggle-rasp`.

The packages include the compiled parser. You do not need SBCL or a compiler.
On Windows, RASP uses the shell tools included with the Chezweb installer.
Linux AMD64 packages are built on Ubuntu 22.04; ARM64 packages on Ubuntu 24.04.

`C-x m` selects a sentence. `C-x g` checks the sentence at the cursor.
`C-x r` checks the selected text. `C-x l` records selected sentences you know
are correct, for later grammar improvements. It does not change the grammar.
The examples go in `~/.chezemax/rasp-correct.scm`.
In the results, `q` returns to your text and TAB opens a folded heading.
Type `M-x toggle-rasp` again to turn checking off.

The next Chezweb help update adds `M-x linkgram-help` to reopen the
instructions for both parsers; leave that page with `q`, `C-c q` or `C-g`.

If you already configured `~/.chezemax/rasp-folder`, Chezweb tries that
folder first. Change that file to contain `~/sbcl-rasp` to use this install.

## Build from source

The repository is https://github.com/FemtoEmacs/sbcl-rasp.
Install SBCL, a C compiler and make, then run `make` and `make check`.
`make -C rasp dist` puts the parser package in `build/dist/sbcl-rasp`.
Windows builds use MSYS2 UCRT64, with make, flex, GCC and SBCL installed.
The source archive in each release matches its binary packages.
