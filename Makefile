.PHONY: build check site clean

build check:
	docforge site build . --documents-only

site:
	docforge site build .
	docforge site check .

clean:
	docforge site clean .
