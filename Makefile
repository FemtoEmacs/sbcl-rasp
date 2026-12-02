# sbcl-rasp: build and test every component from here.
#   make         build RASP and, on macOS, the Browsered helper
#   make check   run the RASP and qprolog tests
#   make check-gaps  measure how RASP handles gaps (a report, not a test)
SBCL ?= sbcl

.PHONY: all rasp browsered qprolog check check-gaps clean

all: rasp browsered qprolog

rasp:
	$(MAKE) -C rasp

browsered:
	$(MAKE) -C browsered

qprolog:
	@echo "qprolog: nothing to build (it is loaded by SBCL at run time)."

check-gaps: rasp
	$(MAKE) -C rasp check-gaps

check: rasp
	sh rasp/tests/crlf-pipeline.sh
	$(MAKE) -C rasp check
	cd qprolog && $(SBCL) --dynamic-space-size 4GB --control-stack-size 512MB \
	    --non-interactive --load tests/basic.lisp

clean:
	$(MAKE) -C rasp clean
	$(MAKE) -C browsered clean

# Optional small editor: C owns the command loop and embeds femtoscheme.
.PHONY: schememax check-schememax check-schememax-ui
schememax:
	$(MAKE) -C schememax

check-schememax:
	$(MAKE) -C schememax check

check-schememax-ui:
	$(MAKE) -C schememax check-ui
