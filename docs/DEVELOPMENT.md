# Разработка

Создайте ветку от актуального исходного состояния. Для проверки используйте Linux, Python 3.10+, Lua 5.1, luac5.1, luacheck и Chromium. Установите зависимости из tools/auctionator/requirements.txt, для браузерного теста — playwright. Полная воспроизводимая последовательность и точные пути находятся в .github/workflows/validate.yml. Проект не требует игры для внешнего стенда.

1. python3 tools/validation/dependencies.py /tmp/fcc-inputs загружает проверенный SHA-256 дистрибутива Auctionator-359 и закреплённый файл интерфейса Forever.
2. python3 tools/validation/catalog.py проверяет архив и текущие таблицы. Изменения каталога требуют синхронного обновления источников, связей и подтверждённых полей.
3. lua5.1 tests/auction.lua /tmp/fcc-inputs проверяет штатный путь. Следующий вызов в workflow передаёт LibAHTab и отдельный путь LibStub. tests/regression/market.lua изолирует расчёты и события.
4. python3 -m unittest discover -s tests/unit и lua5.1 tools/benchmarks/market.lua проверяют автономные данные и время CPU.
5. python3 tools/build/package.py компилирует автономный HTML и собирает ZIP из TOC. python3 tests/integration/preview.py запускает проверку в браузере.

Для нового рыночного сохранения следуйте research/auctionator/README.md. Для релиза подберите новый prerelease-тег, измените TOC и release/candidate.json. Публикация привязана к успешному повторному выполнению стенда для того же SHA. Исходные аккаунтные данные остаются локальными.

Для обычного релиза укажите одинаковую числовую версию в TOC и release/candidate.json. Публикация запускается из main после тестов. Предпросмотр содержит автономный атлас 18×18, построенный по icon_file_id из verification/catalog-check.zip, путям wowdev/wow-listfile и игровым миниатюрам Wowhead. Для 10008 в таблице задан нулевой ID, миниатюра взята по имени inv_misc_cape_11 из карточки предмета. В игре текстуры предоставляет C_Item.GetItemIconByID.
