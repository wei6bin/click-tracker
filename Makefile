# ClickTracker - build, bundle and install the menu bar app.
#
#   make build                 compile (CONFIG=debug|release)
#   make app                   produce dist/ClickTracker.app
#   make run                   build, bundle, relaunch the app
#   make install               copy the bundle into /Applications
#   make uninstall             remove it from /Applications
#   make clean                 delete build artefacts
#   make signing-identity      create the signing certificate (run once)
#   make reset-permission      forget the Accessibility grant
#   make settings              open Privacy & Security > Accessibility
#
# Variables: CONFIG=debug|release  DIST=<dir>  ARGS="…" (passed to swift build)

APP_NAME   := ClickTracker
BUNDLE_ID  := com.weibin.ClickTracker
CONFIG     ?= release
DIST       ?= dist
ARGS       ?=

# Signing identity. This decides whether the Accessibility grant survives a
# rebuild: signing with a certificate makes macOS record the grant against the
# certificate, while an ad-hoc signature ("-") makes it record the binary's
# hash, which changes every time you build. Falls back to ad-hoc when the
# certificate is absent, so the project still builds on a fresh machine.
# Run `make signing-identity` once to create it.
SIGN_ID    ?= ClickTracker Dev
SIGN       := $(shell security find-identity -p codesigning 2>/dev/null | grep -qF '$(SIGN_ID)' && echo '$(SIGN_ID)' || echo -)

BIN        := .build/$(CONFIG)/$(APP_NAME)
APP        := $(DIST)/$(APP_NAME).app
CONTENTS   := $(APP)/Contents

.DEFAULT_GOAL := help
.PHONY: help build test signing-identity app run install uninstall clean reset-permission settings kill

help: ## Show this help
	@grep -E '^[a-z-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'
	@echo ""
	@echo "  Variables: CONFIG=debug|release  DIST=<dir>  ARGS=\"…\""

build: ## Compile the executable
	swift build -c $(CONFIG) $(ARGS)

test: ## Run the test suite
	swift test $(ARGS)

signing-identity: ## Create the self-signed identity that keeps the grant valid across rebuilds
	@./scripts/create-signing-identity.sh "$(SIGN_ID)"

app: build ## Assemble dist/ClickTracker.app
	@rm -rf "$(APP)"
	@mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources"
	@cp "$(BIN)" "$(CONTENTS)/MacOS/$(APP_NAME)"
	@cp Resources/Info.plist "$(CONTENTS)/Info.plist"
	@printf 'APPL????' > "$(CONTENTS)/PkgInfo"
	@codesign --force --sign "$(SIGN)" --identifier "$(BUNDLE_ID)" "$(APP)"
	@echo "built $(APP) (signed: $(SIGN))"
	@[ "$(SIGN)" = "-" ] && echo "  note: ad-hoc signature, the Accessibility grant will not survive the next rebuild - run 'make signing-identity'" || true

run: app kill ## Rebuild and relaunch
	@open "$(APP)"

kill: ## Quit any running instance
	@pkill -x "$(APP_NAME)" 2>/dev/null || true
	@sleep 0.3

install: app ## Copy the bundle into /Applications
	@pkill -x "$(APP_NAME)" 2>/dev/null || true
	@rm -rf "/Applications/$(APP_NAME).app"
	@cp -R "$(APP)" /Applications/
	@echo "installed /Applications/$(APP_NAME).app"

uninstall: ## Remove the bundle from /Applications
	@pkill -x "$(APP_NAME)" 2>/dev/null || true
	@rm -rf "/Applications/$(APP_NAME).app"

clean: ## Delete build artefacts
	@rm -rf .build "$(DIST)"

reset-permission: ## Forget the Accessibility grant, so macOS asks again
	@tccutil reset Accessibility "$(BUNDLE_ID)" || true

settings: ## Open Privacy & Security > Accessibility
	@open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
