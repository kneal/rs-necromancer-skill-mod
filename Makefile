# Thin wrapper over tools/dw.py. Everything also works as `python tools/dw.py <command>`.
# Override on the command line, e.g.  make install MOD=MyMod PYTHON=py
MOD    ?= Necromancy
PYTHON ?= python
COUNT  ?= 1
DW     := $(PYTHON) tools/dw.py

.PHONY: help doctor schemas validate validate-all new-id new-mod install uninstall \
        rollback play logs find-asset cook pack dist dev test

help:
	@echo "Targets: doctor schemas validate validate-all new-id new-mod install uninstall"
	@echo "         rollback play logs find-asset Q=x cook pack dist dev test   (MOD=$(MOD))"

doctor:
	$(DW) doctor

schemas:
	$(DW) schemas

validate:
	$(DW) validate $(MOD)

validate-all:
	$(DW) validate

new-id:
	$(DW) new-id --count $(COUNT)

new-mod:
	$(DW) new-mod $(MOD)

install:
	$(DW) install $(MOD)

uninstall:
	$(DW) uninstall $(MOD)

rollback:
	$(DW) rollback $(MOD)

play:
	$(DW) play

logs:
	$(DW) logs $(MOD) --follow

find-asset:
	$(DW) find-asset "$(Q)"

cook:
	$(DW) cook

pack:
	$(DW) pack $(MOD)

dist:
	$(DW) dist $(MOD)

# One loop from source to game. install re-validates and blocks on errors.
dev: validate install play

test:
	$(PYTHON) -m pytest -q tests
