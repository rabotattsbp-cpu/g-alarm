# G Design 1.0

Веб-превью 0.8.5. Единая палитра и слои: фон #080d15, поверхность #152436, глубина #294762, акцент #78bcef, текст #edf4fc. Многослойные градиенты, тонкие SVG-иконки, умеренные блики. Время является главным визуальным акцентом. Редактор сохраняет единственную кнопку подтверждения в виде круглой галочки, удаление внизу, адаптацию по высоте. Уменьшение движения учитывает prefers-reduced-motion. Системные функции не имитируются как реально работающие. Нативная адаптация и тактильная отдача требуют отдельной реализации и проверки на iPhone. Дизайн не считается подтверждённым пользовательским исследованием до сравнительного теста.

## G Design / G Motion / G Quality 1.1 (0.9.16)
Цвета и геометрия сохранены. Параметры движения вынесены в CSS custom properties и G_MOTION, соответствие проверяется в CI. Колёса времени переиспользуют три DOM-элемента, шаг считается за O(1), прерванный жест возвращает исходное значение. В режиме reduced-motion удаление без анимации. Сохранены проверки midpoint, свайпа, защиты данных и автопубликации. G Quality сравнивает два снимка редактора в одном состоянии в каждом браузере; это тест стабильности, не сравнение с утверждённым историческим эталоном. Скриншоты доступны в артефактах CI.

## Audit 2.0 — 0.9.18
Approved layout, icon geometry and colors unchanged. Bound weather JSON to 128 KiB, block redirects and non-allowlisted endpoints, omit referrer, abort when hidden, round newly selected coordinates. Offline manual and deferred updates must not navigate; reconnect rechecks manifest instead of applying an obsolete pending build. Regression checks added to both browser suites; physical Safari remains a separate test.
