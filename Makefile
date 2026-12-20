.PHONY: all build install uninstall preview render clean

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

clean:
	rm -rf build
