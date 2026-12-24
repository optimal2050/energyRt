# Cheat sheet: Project space

The project folder: where models, repositories, datasets, scenarios and
reports are stored, and the functions that save, load, version, copy and
share them

[PDF, A4, 2
pages](https://energyRt.org/cheatsheets/energyRt-cheatsheet-projects.pdf)
· energyRt 0.91.5.9032 (dev) · 2026-12-23

The project folder

![Objects of the R session on the left, the stores of the project folder
in the middle, one scenario folder opened up on the right, with the
function that writes each
part](data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCA5NjAgNDA0IiB3aWR0aD0iOTYwIiBoZWlnaHQ9IjQwNCIgZm9udC1mYW1pbHk9IkFyaWFsLCBIZWx2ZXRpY2EsIHNhbnMtc2VyaWYiPgo8ZGVmcz48bWFya2VyIGlkPSJhaCIgdmlld0JveD0iMCAwIDEwIDEwIiByZWZYPSI4LjUiIHJlZlk9IjUiIG1hcmtlcldpZHRoPSI1LjUiIG1hcmtlckhlaWdodD0iNS41IiBvcmllbnQ9ImF1dG8tc3RhcnQtcmV2ZXJzZSI+PHBhdGggZD0iTTAsMCBMMTAsNSBMMCwxMCB6IiBmaWxsPSIjNEEyMzVBIi8+PC9tYXJrZXI+PG1hcmtlciBpZD0iYWciIHZpZXdCb3g9IjAgMCAxMCAxMCIgcmVmWD0iOC41IiByZWZZPSI1IiBtYXJrZXJXaWR0aD0iNiIgbWFya2VySGVpZ2h0PSI2IiBvcmllbnQ9ImF1dG8iPjxwYXRoIGQ9Ik0wLDAgTDEwLDUgTDAsMTAgeiIgZmlsbD0iIzVENkQ3RSIvPjwvbWFya2VyPjwvZGVmcz4KPHJlY3Qgd2lkdGg9Ijk2MCIgaGVpZ2h0PSI0MDQiIGZpbGw9IiNGRkZGRkYiLz4KPHJlY3QgeD0iMjc0IiB5PSIxMiIgd2lkdGg9IjY3NiIgaGVpZ2h0PSIzODIiIHJ4PSIyMiIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjQTkzMjI2IiBzdHJva2Utd2lkdGg9IjIuMiIgc3Ryb2tlLWRhc2hhcnJheT0iMTEgNyIvPgo8dGV4dCB4PSIyOTYiIHk9IjM0IiBmb250LXNpemU9IjE0IiBmaWxsPSIjQTkzMjI2IiB0ZXh0LWFuY2hvcj0ic3RhcnQiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSIgZm9udC13ZWlnaHQ9ImJvbGQiPm15X3Byb2plY3QvPC90ZXh0Pgo8dGV4dCB4PSI3NSIgeT0iMzQiIGZvbnQtc2l6ZT0iMTQiIGZpbGw9IiNBOTMyMjYiIHRleHQtYW5jaG9yPSJtaWRkbGUiPlIgc2Vzc2lvbjwvdGV4dD4KPHJlY3QgeD0iMTQiIHk9IjQ4IiB3aWR0aD0iMTIyIiBoZWlnaHQ9IjMyIiByeD0iNiIgZmlsbD0iI0Y0RjZGNyIgc3Ryb2tlPSIjOTlBM0E0IiBzdHJva2Utd2lkdGg9IjEuMiIvPgo8dGV4dCB4PSI3NSIgeT0iNjkiIGZvbnQtc2l6ZT0iMTQiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJtaWRkbGUiPmRhdGFzZXQ8L3RleHQ+CjxyZWN0IHg9IjI5MiIgeT0iNDgiIHdpZHRoPSIxNTAiIGhlaWdodD0iMzIiIHJ4PSI2IiBmaWxsPSIjRkZGRkZGIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMS42Ii8+Cjx0ZXh0IHg9IjM2NyIgeT0iNjkiIGZvbnQtc2l6ZT0iMTMuNSIgZmlsbD0iIzRBMjM1QSIgdGV4dC1hbmNob3I9Im1pZGRsZSIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIiBmb250LXdlaWdodD0iYm9sZCI+ZGF0YXNldHMvPC90ZXh0Pgo8bGluZSB4MT0iMTQzIiB5MT0iNjQiIHgyPSIyODUiIHkyPSI2NCIgc3Ryb2tlPSIjNEEyMzVBIiBzdHJva2Utd2lkdGg9IjIuNiIgbWFya2VyLWVuZD0idXJsKCNhaCkiIG1hcmtlci1zdGFydD0idXJsKCNhaCkiLz4KPHRleHQgeD0iMjE0IiB5PSI1NyIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnNhdmVfZGF0YXNldCgpPC90ZXh0Pgo8dGV4dCB4PSIyMTQiIHk9IjgwIiBmb250LXNpemU9IjExLjUiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJtaWRkbGUiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSI+bG9hZF9kYXRhc2V0KCk8L3RleHQ+CjxyZWN0IHg9IjE0IiB5PSIxMDQiIHdpZHRoPSIxMjIiIGhlaWdodD0iMzIiIHJ4PSI2IiBmaWxsPSIjRjRGNkY3IiBzdHJva2U9IiM5OUEzQTQiIHN0cm9rZS13aWR0aD0iMS4yIi8+Cjx0ZXh0IHg9Ijc1IiB5PSIxMjUiIGZvbnQtc2l6ZT0iMTQiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJtaWRkbGUiPnJlcG9zaXRvcnk8L3RleHQ+CjxyZWN0IHg9IjI5MiIgeT0iMTA0IiB3aWR0aD0iMTUwIiBoZWlnaHQ9IjMyIiByeD0iNiIgZmlsbD0iI0ZGRkZGRiIgc3Ryb2tlPSIjNEEyMzVBIiBzdHJva2Utd2lkdGg9IjEuNiIvPgo8dGV4dCB4PSIzNjciIHk9IjEyNSIgZm9udC1zaXplPSIxMy41IiBmaWxsPSIjNEEyMzVBIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj5yZXBvc2l0b3JpZXMvPC90ZXh0Pgo8bGluZSB4MT0iMTQzIiB5MT0iMTIwIiB4Mj0iMjg1IiB5Mj0iMTIwIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMi42IiBtYXJrZXItZW5kPSJ1cmwoI2FoKSIgbWFya2VyLXN0YXJ0PSJ1cmwoI2FoKSIvPgo8dGV4dCB4PSIyMTQiIHk9IjExMyIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnNhdmVfcmVwb3NpdG9yeSgpPC90ZXh0Pgo8dGV4dCB4PSIyMTQiIHk9IjEzNiIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPmxvYWRfcmVwb3NpdG9yeSgpPC90ZXh0Pgo8cmVjdCB4PSIxNCIgeT0iMTYwIiB3aWR0aD0iMTIyIiBoZWlnaHQ9IjMyIiByeD0iNiIgZmlsbD0iI0Y0RjZGNyIgc3Ryb2tlPSIjOTlBM0E0IiBzdHJva2Utd2lkdGg9IjEuMiIvPgo8dGV4dCB4PSI3NSIgeT0iMTgxIiBmb250LXNpemU9IjE0IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIj5tb2RlbDwvdGV4dD4KPHJlY3QgeD0iMjkyIiB5PSIxNjAiIHdpZHRoPSIxNTAiIGhlaWdodD0iMzIiIHJ4PSI2IiBmaWxsPSIjRkZGRkZGIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMS42Ii8+Cjx0ZXh0IHg9IjM2NyIgeT0iMTgxIiBmb250LXNpemU9IjEzLjUiIGZpbGw9IiM0QTIzNUEiIHRleHQtYW5jaG9yPSJtaWRkbGUiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSIgZm9udC13ZWlnaHQ9ImJvbGQiPm1vZGVscy88L3RleHQ+CjxsaW5lIHgxPSIxNDMiIHkxPSIxNzYiIHgyPSIyODUiIHkyPSIxNzYiIHN0cm9rZT0iIzRBMjM1QSIgc3Ryb2tlLXdpZHRoPSIyLjYiIG1hcmtlci1lbmQ9InVybCgjYWgpIiBtYXJrZXItc3RhcnQ9InVybCgjYWgpIi8+Cjx0ZXh0IHg9IjIxNCIgeT0iMTY5IiBmb250LXNpemU9IjExLjUiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJtaWRkbGUiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSI+c2F2ZV9tb2RlbCgpPC90ZXh0Pgo8dGV4dCB4PSIyMTQiIHk9IjE5MiIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPmxvYWRfbW9kZWwoKTwvdGV4dD4KPHJlY3QgeD0iMTQiIHk9IjIxNiIgd2lkdGg9IjEyMiIgaGVpZ2h0PSIzMiIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNzUiIHk9IjIzNyIgZm9udC1zaXplPSIxNCIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9Im1pZGRsZSI+c2NlbmFyaW88L3RleHQ+CjxyZWN0IHg9IjI5MiIgeT0iMjE2IiB3aWR0aD0iMTUwIiBoZWlnaHQ9IjMyIiByeD0iNiIgZmlsbD0iI0ZGRkZGRiIgc3Ryb2tlPSIjNEEyMzVBIiBzdHJva2Utd2lkdGg9IjEuNiIvPgo8dGV4dCB4PSIzNjciIHk9IjIzNyIgZm9udC1zaXplPSIxMy41IiBmaWxsPSIjNEEyMzVBIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj5zY2VuYXJpb3MvPC90ZXh0Pgo8bGluZSB4MT0iMTQzIiB5MT0iMjMyIiB4Mj0iMjg1IiB5Mj0iMjMyIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMi42IiBtYXJrZXItZW5kPSJ1cmwoI2FoKSIgbWFya2VyLXN0YXJ0PSJ1cmwoI2FoKSIvPgo8dGV4dCB4PSIyMTQiIHk9IjIyNSIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnNhdmVfc2NlbmFyaW8oKTwvdGV4dD4KPHRleHQgeD0iMjE0IiB5PSIyNDgiIGZvbnQtc2l6ZT0iMTEuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9Im1pZGRsZSIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIj5sb2FkX3NjZW5hcmlvKCk8L3RleHQ+CjxyZWN0IHg9IjE0IiB5PSIyNzIiIHdpZHRoPSIxMjIiIGhlaWdodD0iMzIiIHJ4PSI2IiBmaWxsPSIjRjRGNkY3IiBzdHJva2U9IiM5OUEzQTQiIHN0cm9rZS13aWR0aD0iMS4yIi8+Cjx0ZXh0IHg9Ijc1IiB5PSIyOTMiIGZvbnQtc2l6ZT0iMTQiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJtaWRkbGUiPnJlcG9ydDwvdGV4dD4KPHJlY3QgeD0iMjkyIiB5PSIyNzIiIHdpZHRoPSIxNTAiIGhlaWdodD0iMzIiIHJ4PSI2IiBmaWxsPSIjRkZGRkZGIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMS42Ii8+Cjx0ZXh0IHg9IjM2NyIgeT0iMjkzIiBmb250LXNpemU9IjEzLjUiIGZpbGw9IiM0QTIzNUEiIHRleHQtYW5jaG9yPSJtaWRkbGUiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSIgZm9udC13ZWlnaHQ9ImJvbGQiPnJlcG9ydHMvPC90ZXh0Pgo8bGluZSB4MT0iMTQzIiB5MT0iMjg4IiB4Mj0iMjg1IiB5Mj0iMjg4IiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMi42IiBtYXJrZXItZW5kPSJ1cmwoI2FoKSIvPgo8dGV4dCB4PSIyMTQiIHk9IjI4MSIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnJlcG9ydCgpPC90ZXh0Pgo8cmVjdCB4PSIxNCIgeT0iMzEyIiB3aWR0aD0iMTIyIiBoZWlnaHQ9IjMyIiByeD0iNiIgZmlsbD0iI0Y0RjZGNyIgc3Ryb2tlPSIjOTlBM0E0IiBzdHJva2Utd2lkdGg9IjEuMiIvPgo8dGV4dCB4PSI3NSIgeT0iMzMzIiBmb250LXNpemU9IjE0IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIj5sZXZlbGl6ZWQgY29zdDwvdGV4dD4KPHJlY3QgeD0iMjkyIiB5PSIzMTIiIHdpZHRoPSIxNTAiIGhlaWdodD0iMzIiIHJ4PSI2IiBmaWxsPSIjRkZGRkZGIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMS42Ii8+Cjx0ZXh0IHg9IjM2NyIgeT0iMzMzIiBmb250LXNpemU9IjEzLjUiIGZpbGw9IiM0QTIzNUEiIHRleHQtYW5jaG9yPSJtaWRkbGUiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSIgZm9udC13ZWlnaHQ9ImJvbGQiPmxldmNvc3RzLzwvdGV4dD4KPGxpbmUgeDE9IjE0MyIgeTE9IjMyOCIgeDI9IjI4NSIgeTI9IjMyOCIgc3Ryb2tlPSIjNEEyMzVBIiBzdHJva2Utd2lkdGg9IjIuNiIgbWFya2VyLWVuZD0idXJsKCNhaCkiLz4KPHRleHQgeD0iMjE0IiB5PSIzMjEiIGZvbnQtc2l6ZT0iMTEuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9Im1pZGRsZSIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIj5sZXZjb3N0KCk8L3RleHQ+CjxsaW5lIHgxPSIzMTgiIHkxPSIxMDIiIHgyPSIzMTgiIHkyPSI4MyIgc3Ryb2tlPSIjNUQ2RDdFIiBzdHJva2Utd2lkdGg9IjEuNiIgbWFya2VyLWVuZD0idXJsKCNhZykiLz4KPHRleHQgeD0iMzI4IiB5PSI5NiIgZm9udC1zaXplPSIxMSIgZmlsbD0iIzVENkQ3RSIgdGV4dC1hbmNob3I9InN0YXJ0Ij5yZWZlcnMgdG88L3RleHQ+CjxsaW5lIHgxPSIzMTgiIHkxPSIxNTgiIHgyPSIzMTgiIHkyPSIxMzkiIHN0cm9rZT0iIzVENkQ3RSIgc3Ryb2tlLXdpZHRoPSIxLjYiIG1hcmtlci1lbmQ9InVybCgjYWcpIi8+Cjx0ZXh0IHg9IjMyOCIgeT0iMTUyIiBmb250LXNpemU9IjExIiBmaWxsPSIjNUQ2RDdFIiB0ZXh0LWFuY2hvcj0ic3RhcnQiPnJlZmVycyB0bzwvdGV4dD4KPGxpbmUgeDE9IjMxOCIgeTE9IjIxNCIgeDI9IjMxOCIgeTI9IjE5NSIgc3Ryb2tlPSIjNUQ2RDdFIiBzdHJva2Utd2lkdGg9IjEuNiIgbWFya2VyLWVuZD0idXJsKCNhZykiLz4KPHRleHQgeD0iMzI4IiB5PSIyMDgiIGZvbnQtc2l6ZT0iMTEiIGZpbGw9IiM1RDZEN0UiIHRleHQtYW5jaG9yPSJzdGFydCI+cmVmZXJzIHRvPC90ZXh0Pgo8cmVjdCB4PSIyOTIiIHk9IjM1NCIgd2lkdGg9IjE1MCIgaGVpZ2h0PSIyOCIgcng9IjYiIGZpbGw9IiNGRkZGRkYiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iMzY3IiB5PSIzNzIiIGZvbnQtc2l6ZT0iMTEuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9Im1pZGRsZSIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIj5lbmVyZ3lSdF9yZWdpc3RyeS5jc3Y8L3RleHQ+CjxsaW5lIHgxPSIxNDMiIHkxPSIzNjgiIHgyPSIyODUiIHkyPSIzNjgiIHN0cm9rZT0iIzRBMjM1QSIgc3Ryb2tlLXdpZHRoPSIyLjYiIG1hcmtlci1lbmQ9InVybCgjYWgpIiBtYXJrZXItc3RhcnQ9InVybCgjYWgpIi8+Cjx0ZXh0IHg9IjIxNCIgeT0iMzYxIiBmb250LXNpemU9IjExLjUiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJtaWRkbGUiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSI+bG9hZF9yZWdpc3RyeSgpPC90ZXh0Pgo8cmVjdCB4PSIxNCIgeT0iMzU0IiB3aWR0aD0iMTIyIiBoZWlnaHQ9IjI4IiByeD0iNiIgZmlsbD0iI0Y0RjZGNyIgc3Ryb2tlPSIjOTlBM0E0IiBzdHJva2Utd2lkdGg9IjEuMiIvPgo8dGV4dCB4PSI3NSIgeT0iMzcyIiBmb250LXNpemU9IjEzIiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ibWlkZGxlIj5pbmRleCBvZiBlbnRyaWVzPC90ZXh0Pgo8cGF0aCBkPSJNIDQ0MiAyMTYgTCA0ODAgNTAgTCA0ODAgMzc2IEwgNDQyIDI0OCB6IiBmaWxsPSIjNEEyMzVBIiBmaWxsLW9wYWNpdHk9IjAuMDciLz4KPHJlY3QgeD0iNDgwIiB5PSI0NCIgd2lkdGg9IjQ1NCIgaGVpZ2h0PSIzMzgiIHJ4PSI2IiBmaWxsPSIjRkZGRkZGIiBzdHJva2U9IiM0QTIzNUEiIHN0cm9rZS13aWR0aD0iMS42Ii8+Cjx0ZXh0IHg9IjQ5NCIgeT0iNjUiIGZvbnQtc2l6ZT0iMTMiIGZpbGw9IiM0QTIzNUEiIHRleHQtYW5jaG9yPSJzdGFydCIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIiBmb250LXdlaWdodD0iYm9sZCI+c2NlbmFyaW9zL0JBU0UtVE9ZLWFubnVhbC1UT1lfSE9SSVpPTi88L3RleHQ+CjxyZWN0IHg9IjQ5NCIgeT0iODAiIHdpZHRoPSI5NiIgaGVpZ2h0PSIyNSIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNTAyIiB5PSI5NyIgZm9udC1zaXplPSIxMi41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ic3RhcnQiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSIgZm9udC13ZWlnaHQ9ImJvbGQiPnNjZW5hcmlvLnltbDwvdGV4dD4KPHRleHQgeD0iNTk5IiB5PSI5NyIgZm9udC1zaXplPSIxMiIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0Ij5tYW5pZmVzdCwgd2l0aCBzY2VuLnJkczogdGhlIG9iamVjdDwvdGV4dD4KPHRleHQgeD0iOTIyIiB5PSI5NyIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjNEEyMzVBIiB0ZXh0LWFuY2hvcj0iZW5kIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnNhdmVfc2NlbmFyaW8oKTwvdGV4dD4KPHJlY3QgeD0iNDk0IiB5PSIxMTciIHdpZHRoPSI5NiIgaGVpZ2h0PSIyNSIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNTAyIiB5PSIxMzQiIGZvbnQtc2l6ZT0iMTIuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0IiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj5tb2RJbnAvPC90ZXh0Pgo8dGV4dCB4PSI1OTkiIHk9IjEzNCIgZm9udC1zaXplPSIxMiIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0Ij50aGUgcHJvYmxlbTogc2V0cywgbWFwcywgcGFyYW1ldGVyczwvdGV4dD4KPHRleHQgeD0iOTIyIiB5PSIxMzQiIGZvbnQtc2l6ZT0iMTEuNSIgZmlsbD0iIzRBMjM1QSIgdGV4dC1hbmNob3I9ImVuZCIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIj5pbnRlcnBvbGF0ZV9tb2RlbCgpPC90ZXh0Pgo8cmVjdCB4PSI0OTQiIHk9IjE1NCIgd2lkdGg9Ijk2IiBoZWlnaHQ9IjI1IiByeD0iNiIgZmlsbD0iI0Y0RjZGNyIgc3Ryb2tlPSIjOTlBM0E0IiBzdHJva2Utd2lkdGg9IjEuMiIvPgo8dGV4dCB4PSI1MDIiIHk9IjE3MSIgZm9udC1zaXplPSIxMi41IiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ic3RhcnQiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSIgZm9udC13ZWlnaHQ9ImJvbGQiPnJ1bnMvPC90ZXh0Pgo8dGV4dCB4PSI1OTkiIHk9IjE3MSIgZm9udC1zaXplPSIxMiIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0Ij5vbmUgZm9sZGVyIHBlciBzb2x2ZTwvdGV4dD4KPHJlY3QgeD0iNTE0IiB5PSIxOTEiIHdpZHRoPSI5NiIgaGVpZ2h0PSIyNSIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNTIyIiB5PSIyMDgiIGZvbnQtc2l6ZT0iMTIuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0IiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj5nbHBrLzwvdGV4dD4KPHRleHQgeD0iNjE5IiB5PSIyMDgiIGZvbnQtc2l6ZT0iMTIiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJzdGFydCI+bW9kZWwgZmlsZXMgYW5kIHJ1bi55bWw8L3RleHQ+Cjx0ZXh0IHg9IjkyMiIgeT0iMjA4IiBmb250LXNpemU9IjExLjUiIGZpbGw9IiM0QTIzNUEiIHRleHQtYW5jaG9yPSJlbmQiIGZvbnQtZmFtaWx5PSJDb25zb2xhcywgTWVubG8sIG1vbm9zcGFjZSI+d3JpdGVfbW9kZWwoKTwvdGV4dD4KPHJlY3QgeD0iNTM0IiB5PSIyMjgiIHdpZHRoPSI5NiIgaGVpZ2h0PSIyNSIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNTQyIiB5PSIyNDUiIGZvbnQtc2l6ZT0iMTIuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0IiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj5vdXRwdXQvPC90ZXh0Pgo8dGV4dCB4PSI2MzkiIHk9IjI0NSIgZm9udC1zaXplPSIxMiIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0Ij50aGUgc29sdmVyJ3MgcmF3IGZpbGVzPC90ZXh0Pgo8dGV4dCB4PSI5MjIiIHk9IjI0NSIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjNEEyMzVBIiB0ZXh0LWFuY2hvcj0iZW5kIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnNvbHZlX3NjZW5hcmlvKCk8L3RleHQ+CjxyZWN0IHg9IjUzNCIgeT0iMjY1IiB3aWR0aD0iOTYiIGhlaWdodD0iMjUiIHJ4PSI2IiBmaWxsPSIjRjRGNkY3IiBzdHJva2U9IiM5OUEzQTQiIHN0cm9rZS13aWR0aD0iMS4yIi8+Cjx0ZXh0IHg9IjU0MiIgeT0iMjgyIiBmb250LXNpemU9IjEyLjUiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJzdGFydCIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIiBmb250LXdlaWdodD0iYm9sZCI+bW9kT3V0LzwvdGV4dD4KPHRleHQgeD0iNjM5IiB5PSIyODIiIGZvbnQtc2l6ZT0iMTIiIGZpbGw9IiMxQzI4MzMiIHRleHQtYW5jaG9yPSJzdGFydCI+dGhlIHNvbHV0aW9uPC90ZXh0Pgo8dGV4dCB4PSI5MjIiIHk9IjI4MiIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjNEEyMzVBIiB0ZXh0LWFuY2hvcj0iZW5kIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnJlYWRfc29sdXRpb24oKTwvdGV4dD4KPHJlY3QgeD0iNTE0IiB5PSIzMDIiIHdpZHRoPSI5NiIgaGVpZ2h0PSIyNSIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNTIyIiB5PSIzMTkiIGZvbnQtc2l6ZT0iMTIuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0IiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj55MjAzMC88L3RleHQ+Cjx0ZXh0IHg9IjYxOSIgeT0iMzE5IiBmb250LXNpemU9IjEyIiBmaWxsPSIjMUMyODMzIiB0ZXh0LWFuY2hvcj0ic3RhcnQiPmEgc2NvcGUgdmFyaWFudDwvdGV4dD4KPHRleHQgeD0iOTIyIiB5PSIzMTkiIGZvbnQtc2l6ZT0iMTEuNSIgZmlsbD0iIzRBMjM1QSIgdGV4dC1hbmNob3I9ImVuZCIgZm9udC1mYW1pbHk9IkNvbnNvbGFzLCBNZW5sbywgbW9ub3NwYWNlIj5zb2x2ZV9zY2VuYXJpbyh2YXJpYW50ID0gKTwvdGV4dD4KPHJlY3QgeD0iNDk0IiB5PSIzMzkiIHdpZHRoPSI5NiIgaGVpZ2h0PSIyNSIgcng9IjYiIGZpbGw9IiNGNEY2RjciIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjIiLz4KPHRleHQgeD0iNTAyIiB5PSIzNTYiIGZvbnQtc2l6ZT0iMTIuNSIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0IiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiIGZvbnQtd2VpZ2h0PSJib2xkIj5tb2RPdXQvPC90ZXh0Pgo8dGV4dCB4PSI1OTkiIHk9IjM1NiIgZm9udC1zaXplPSIxMiIgZmlsbD0iIzFDMjgzMyIgdGV4dC1hbmNob3I9InN0YXJ0Ij50aGUgc29sdXRpb24gb2YgYSBjaG9zZW4gcnVuPC90ZXh0Pgo8dGV4dCB4PSI5MjIiIHk9IjM1NiIgZm9udC1zaXplPSIxMS41IiBmaWxsPSIjNEEyMzVBIiB0ZXh0LWFuY2hvcj0iZW5kIiBmb250LWZhbWlseT0iQ29uc29sYXMsIE1lbmxvLCBtb25vc3BhY2UiPnByb21vdGVfc29sdXRpb24oKTwvdGV4dD4KPHBhdGggZD0iTSA1MDMgMTc5IFYgMzE0LjUiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjMiLz4KPHBhdGggZD0iTSA1MDMgMjAzLjUgSCA1MTQiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjMiLz4KPHBhdGggZD0iTSA1MDMgMzE0LjUgSCA1MTQiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjMiLz4KPHBhdGggZD0iTSA1MjMgMjE2IFYgMjc3LjUiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjMiLz4KPHBhdGggZD0iTSA1MjMgMjQwLjUgSCA1MzQiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjMiLz4KPHBhdGggZD0iTSA1MjMgMjc3LjUgSCA1MzQiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzk5QTNBNCIgc3Ryb2tlLXdpZHRoPSIxLjMiLz4KPC9zdmc+Cg==)

Create and open

``` r
create_project("my_project")
open_project("my_project")  # later
close_project()
```

|  |  |
|----|----|
| [`list_projects()`](https://energyRt.org/reference/sibling_projects.html) | the projects of a parent folder |
| [`list_project_users()`](https://energyRt.org/reference/project.html) | sessions that have it open |
| [`project_path()`](https://energyRt.org/reference/sibling_projects.html), [`scenario_path()`](https://energyRt.org/reference/sibling_projects.html) | the folder of one |
| [`delete_project()`](https://energyRt.org/reference/project.html) | the folder and all its stores |

Save and load

|  |  |  |  |  |
|----|----|----|----|----|
| **store** | **save** | **load** | **load, short form** | **freeze a version** |
| datasets | [`save_dataset()`](https://energyRt.org/reference/dataset_store.html) | [`load_dataset()`](https://energyRt.org/reference/dataset_store.html) | [`getDataset()`](https://energyRt.org/reference/accessors.html) | [`seal_dataset()`](https://energyRt.org/reference/seal.html) |
| repositories | [`save_repository()`](https://energyRt.org/reference/repo_store.html) | [`load_repository()`](https://energyRt.org/reference/repo_store.html) | [`getRepository()`](https://energyRt.org/reference/accessors.html) | [`seal_repository()`](https://energyRt.org/reference/seal.html) |
| models | [`save_model()`](https://energyRt.org/reference/model_store.html) | [`load_model()`](https://energyRt.org/reference/model_store.html) | [`getModel()`](https://energyRt.org/reference/accessors.html) | [`seal_model()`](https://energyRt.org/reference/seal.html) |
| scenarios | [`save_scenario()`](https://energyRt.org/reference/save_scenario.html) | [`load_scenario()`](https://energyRt.org/reference/load_scenario.html) | [`getScenario()`](https://energyRt.org/reference/accessors.html) | [`seal_scenario()`](https://energyRt.org/reference/seal.html) |

``` r
save_model(TOY)
TOY <- load_model("TOY")
BASE <- save_scenario(BASE)
BASE <- load_scenario("BASE")
```

File formats

|  |  |
|----|----|
| [`set_save_format()`](https://energyRt.org/reference/save_format.html) | `"arrow"`, `"parquet"`, `"csv"` |
| [`set_save_compression()`](https://energyRt.org/reference/save_format.html) | `"zstd"`, `"lz4"`, `"uncompressed"` |
| [`set_save_compression_level()`](https://energyRt.org/reference/save_format.html) | 1 to 22, for `"zstd"` |

``` r
set_save_format("parquet")
save_scenario(BASE, format = "csv")
```

For the session, or for one save. Files for the solver:
[`set_exchange_format()`](https://energyRt.org/reference/exchange_format.html).

Datasets

[`save_dataset`](https://energyRt.org/reference/dataset_store.html)`(x, name, fun, args, materialize, …)`

A table, or the call that makes it.

``` r
save_dataset(WIND_CF, "wind_cf")
load_dataset("wind_cf")
```

``` out
  region timeslice wval
1     R1    ANNUAL 0.35
```

``` r
save_dataset(
  name = "profiles",
  fun = "energyRt::topia_profiles",
  args = list(regions = c("R01", "R02"))
)
```

A generating call, its result stored with it; `materialize = FALSE`
stores the call alone.

[`load_dataset`](https://energyRt.org/reference/dataset_store.html)`(name, hash, evaluate, …)`

`evaluate = TRUE` runs the call again and compares the results.

Memory and disk

|  |  |
|----|----|
| [`to_disk()`](https://energyRt.org/reference/to_disk.html) | a scenario's tables into its folder |
| [`to_memory()`](https://energyRt.org/reference/to_disk.html) | the tables back into the object |
| [`isInMemory()`](https://energyRt.org/reference/isInMemory.html), [`isOnDisk()`](https://energyRt.org/reference/isOnDisk.html) | where they are |

``` r
BASE <- to_memory(BASE)
isInMemory(BASE)
```

``` out
[1] TRUE
```

The default for new scenarios is the project's:
`create_project(ondisk = )`, `TRUE`, `FALSE` or `"auto"` by size. One
scenario: `interpolate_model(ondisk = )`.

Versions

``` r
seal_model(TOY)
list_versions()[,
  c("name", "version", "status")]
```

``` out
# A tibble: 2 × 3
  name    version  status 
  <chr>   <chr>    <chr>  
1 TOY     91bba8e3 current
2 wind_cf 431baaca current
```

A sealed version is kept under its content hash and is never rewritten.
Models, repositories and scenarios refer to sealed versions; anything
else is copied into the folder that uses it.

[`list_dependents`](https://energyRt.org/reference/list_dependents.html)`(x, type, version, recursive, …)`

What refers to an entry.

[`unseal_model`](https://energyRt.org/reference/seal.html)`(x, …)`

Also [`unseal_repository()`](https://energyRt.org/reference/seal.html),
[`unseal_dataset()`](https://energyRt.org/reference/seal.html),
[`unseal_scenario()`](https://energyRt.org/reference/seal.html).

[`seal_scenario`](https://energyRt.org/reference/seal.html)`(x, inputs, outputs, …)`

Inputs frozen, new runs still allowed; `outputs = TRUE` freezes the runs
too.

[`load_model`](https://energyRt.org/reference/model_store.html)`(name, hash, …)`

One version, by its short hash.

[`relink_scenario`](https://energyRt.org/reference/relink_scenario.html)`(scenario, model, …)`

Point a saved scenario at another stored model.

[`model_hash`](https://energyRt.org/reference/model_hash.html)`(object)`

The content hash; also
[`repository_hash()`](https://energyRt.org/reference/repository_hash.html),
[`dataset_hash()`](https://energyRt.org/reference/dataset_store.html),
[`object_hash()`](https://energyRt.org/reference/model_hash.html).

Excel workbooks

``` r
write_technology_xlsx(EGAS,
  "technologies.xlsx")
tech <- read_technology_xlsx(
  "technologies.xlsx")
names(tech)
```

``` out
[1] "EGAS"
```

One sheet per technology; needs *openxlsx*.

[`write_technology_xlsx`](https://energyRt.org/reference/write_technology_xlsx.html)`(x, path, include_empty, info, …)`

One technology, or a list of them.

[`read_technology_xlsx`](https://energyRt.org/reference/read_technology_xlsx.html)`(path, sheet, as_repository)`

A list, or a repository.

The registry

``` r
reg <- load_registry()
reg[, c("type", "name", "parent")]
```

``` out
# A tibble: 4 × 3
  type     name    parent
  <chr>    <chr>   <chr> 
1 scenario BASE    ""    
2 run      glpk    "BASE"
3 dataset  wind_cf ""    
4 model    TOY     ""    
```

One row per saved entry and run.

[`find_in_registry`](https://energyRt.org/reference/registry.html)`(reg, type, name, parent, variant, …)`

Rows by exact match.

[`refresh_registry`](https://energyRt.org/reference/registry.html)`(root, write, …)`

Rebuild it from the folders on disk.

[`newRegistry`](https://energyRt.org/reference/registry.html)`()`

An empty one;
[`create_project()`](https://energyRt.org/reference/accessors.html)
writes it.

[`get_status`](https://energyRt.org/reference/get_status.html)`(x, type, …)`

Sealed, marked, runs, size on disk and lineage of an entry.

Clean up

[`drop_solver_outputs`](https://energyRt.org/reference/drop_solver_outputs.html)`(object, runs, dry_run, …)`

Solver files of runs whose solution has been read.

[`mark_delete`](https://energyRt.org/reference/seal.html)`(x, importance, type, …)`

Queue an entry;
[`unmark_delete()`](https://energyRt.org/reference/seal.html) takes it
back.

[`delete_marked`](https://energyRt.org/reference/seal.html)`(types, max_importance, dry_run, …)`

Delete the queue; `dry_run = TRUE` is the default.

Process specs

``` r
process_to_spec(EGAS, "EGAS.yml")
EGAS <- process_from_spec("EGAS.yml")
```

A technology, storage or trade as a YAML or JSON file.

[`read_process_spec`](https://energyRt.org/reference/read_process_spec.html)`(spec)`

The file as a list.

[`process_spec_code`](https://energyRt.org/reference/process_spec_code.html)`(spec)`

The constructor call of a spec, as text.

[`process_designer`](https://energyRt.org/reference/process_designer.html)`(spec, dir, …)`

A browser form that edits a spec; needs *shiny*.

Copy and move

|  |  |
|----|----|
| **copy** | **move** |
| [`copy_project()`](https://energyRt.org/reference/copy_project.html) | [`move_project()`](https://energyRt.org/reference/copy_project.html) |
| [`copy_dataset()`](https://energyRt.org/reference/copy_entry.html) | [`move_dataset()`](https://energyRt.org/reference/copy_entry.html) |
| [`copy_repository()`](https://energyRt.org/reference/copy_entry.html) | [`move_repository()`](https://energyRt.org/reference/copy_entry.html) |
| [`copy_model()`](https://energyRt.org/reference/copy_entry.html) | [`move_model()`](https://energyRt.org/reference/copy_entry.html) |
| [`copy_scenario()`](https://energyRt.org/reference/copy_entry.html) | [`move_scenario()`](https://energyRt.org/reference/copy_entry.html) |

``` r
copy_scenario("BASE",
  to = "archive",
  name = "BASE_2026")
```

`to`: the folder of another project.

Share

[`prepare_for_sharing`](https://energyRt.org/reference/prepare_for_sharing.html)`(object, path, scope, keep_runs, keep_reports, …)`

A copy without solver files, machine paths and user names.

[`check_local_details`](https://energyRt.org/reference/check_local_details.html)`(object, …)`

Files that still carry them.

Stores elsewhere

|  |  |
|----|----|
| [`set_datasets_path()`](https://energyRt.org/reference/registry_file.html) | datasets |
| [`set_repositories_path()`](https://energyRt.org/reference/registry_file.html) | repositories |
| [`set_models_path()`](https://energyRt.org/reference/registry_file.html) | models |
| [`set_scenarios_path()`](https://energyRt.org/reference/scenarios_path.html) | scenarios |
| [`set_reports_path()`](https://energyRt.org/reference/reports_path.html) | reports |
| [`set_levcost_cache_path()`](https://energyRt.org/reference/reports_path.html) | levelized costs |

One store on another disk, for the session;
[`open_project()`](https://energyRt.org/reference/accessors.html) sets
all of them,
[`set_project_root()`](https://energyRt.org/reference/project_root.html)
the folder that relative paths start at.
[`set_path_builder()`](https://energyRt.org/reference/path_builders.html)
changes how folders are named.

See also: [Workflow &
scenarios](https://energyRt.org/articles/cheatsheet-workflow.html) ·
[Backends &
solvers](https://energyRt.org/articles/cheatsheet-solvers.html) ·
[Reports](https://energyRt.org/articles/cheatsheet-reports.html) ·
[Results](https://energyRt.org/articles/cheatsheet-results.html)
