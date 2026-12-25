.PHONY: app dmg install run clean

app:
	./scripts/build-app.sh

dmg:
	./scripts/build-app.sh --dmg

install: app
	rm -rf /Applications/SiliconFans.app
	cp -R dist/SiliconFans.app /Applications/
	@echo "Installed to /Applications/SiliconFans.app"

run: app
	open dist/SiliconFans.app

clean:
	rm -rf .build dist
