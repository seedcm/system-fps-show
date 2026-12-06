PYTHON ?= python3
PREFIX ?= $(HOME)/.local

.PHONY: all probe probe32 test check install uninstall clean

all: probe

probe:
	$(MAKE) -C probe all

probe32:
	$(MAKE) -C probe 32

test:
	PYTHONPATH=src $(PYTHON) -m unittest discover -s tests -v

check: test probe

install:
	./install.sh

uninstall:
	./uninstall.sh

clean:
	$(MAKE) -C probe clean
	find . -name __pycache__ -type d -prune -exec rm -rf {} +
