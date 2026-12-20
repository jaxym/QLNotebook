.PHONY: all build install uninstall preview render theme theme-reset clean

all: build

build:
	bash scripts/build.sh

install: build
	bash scripts/install.sh

uninstall:
	bash scripts/uninstall.sh

# Opens the sample notebook in a Quick Look window via the installed extension.
preview:
	qlmanage -p samples/example.ipynb >/dev/null 2>&1

# Renders samples/example.ipynb (or NB=path) to build/preview.html for a browser.
render:
	bash scripts/render-tool.sh
	build/qlnb-render $(or $(NB),samples/example.ipynb) build/preview.html

# Sets a Base16 colour scheme for code: make theme THEME=file.yaml [MODE=light|dark]
theme:
	@test -n "$(THEME)" || { echo "usage: make theme THEME=path/to/scheme.yaml [MODE=light|dark]"; exit 1; }
	mkdir -p ~/.config/qlnotebook
	cp "$(THEME)" ~/.config/qlnotebook/theme$(if $(MODE),-$(MODE)).yaml
	qlmanage -r cache >/dev/null 2>&1 || true

# Back to the built-in colours.
theme-reset:
	rm -f ~/.config/qlnotebook/theme*.yaml ~/.config/qlnotebook/theme*.yml
	qlmanage -r cache >/dev/null 2>&1 || true

clean:
	rm -rf build
