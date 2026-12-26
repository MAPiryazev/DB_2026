import html
import math
from pathlib import Path

import cairo

ROOT = Path(__file__).resolve().parent

T = {
    'clients': ('Клиенты банка', [
        ('client_id', 'BIGINT', 'PK', 'Идентификатор клиента', 'Весь диапазон BIGINT', '1'),
        ('full_name', 'VARCHAR(150)', 'NN; CHECK length(trim(full_name)) > 0', 'Полное имя клиента', '1–150 символов; не только пробелы', 'Иванов Иван Иванович'),
        ('birth_date', 'DATE', 'NN', 'Дата рождения', 'Допустимая дата PostgreSQL', '1990-03-14'),
        ('phone', 'VARCHAR(20)', '?', 'Контактный телефон', 'NULL или до 20 символов', '+79991234567'),
    ]),
    'branches': ('Отделения банка', [
        ('branch_id', 'BIGINT', 'PK', 'Идентификатор отделения', 'Весь диапазон BIGINT', '1'),
        ('name', 'VARCHAR(120)', 'NN; CHECK length(trim(name)) > 0', 'Название отделения', '1–120 символов; не только пробелы', 'Центральное'),
        ('address', 'VARCHAR(250)', 'NN; CHECK length(trim(address)) > 0', 'Адрес отделения', '1–250 символов; не только пробелы', 'Москва, ул. Примерная, д. 1'),
    ]),
    'currencies': ('Справочник валют', [
        ('currency_id', 'BIGINT', 'PK', 'Идентификатор валюты', 'Весь диапазон BIGINT', '1'),
        ('code', 'VARCHAR(3)', 'NN; UNIQUE; CHECK code ~ ^[A-Z]{3}$', 'Трёхбуквенный код валюты', 'Ровно три заглавные латинские буквы', 'RUB'),
        ('name', 'VARCHAR(80)', 'NN; CHECK length(trim(name)) > 0', 'Название валюты', '1–80 символов; не только пробелы', 'Российский рубль'),
    ]),
    'accounts': ('Банковские счета', [
        ('account_id', 'BIGINT', 'PK', 'Идентификатор счёта', 'Весь диапазон BIGINT', '1'),
        ('account_number', 'VARCHAR(20)', 'NN; UNIQUE; CHECK account_number ~ ^[0-9]{20}$', 'Уникальный номер счёта', 'Ровно 20 цифр', '40817810000000000001'),
        ('branch_id', 'BIGINT', 'NN; FK → branches.branch_id', 'Отделение открытия', 'Существующий branch_id', '1'),
        ('currency_id', 'BIGINT', 'NN; FK → currencies.currency_id', 'Валюта счёта', 'Существующий currency_id', '1'),
        ('opening_balance', 'NUMERIC(18,2)', 'NN; CHECK opening_balance >= 0', 'Исходное сальдо на начало учёта', 'От 0 до 9999999999999999.99', '1000.00'),
        ('opened_on', 'DATE', 'NN', 'Дата открытия счёта', 'Допустимая дата PostgreSQL', '2026-01-15'),
    ]),
    'account_clients': ('Связь счетов и их владельцев', [
        ('account_id', 'BIGINT', 'PK; FK → accounts.account_id', 'Счёт', 'Существующий account_id', '1'),
        ('client_id', 'BIGINT', 'PK; FK → clients.client_id', 'Владелец счёта', 'Существующий client_id', '1'),
    ]),
    'cards': ('Карты, привязанные к счетам', [
        ('card_id', 'BIGINT', 'PK', 'Идентификатор карты', 'Весь диапазон BIGINT', '1'),
        ('account_id', 'BIGINT', 'NN; FK → accounts.account_id', 'Связанный счёт', 'Существующий account_id', '1'),
        ('last_four', 'VARCHAR(4)', 'NN; CHECK last_four ~ ^[0-9]{4}$', 'Последние четыре цифры номера карты', 'Ровно четыре цифры', '1234'),
        ('expires_on', 'DATE', 'NN', 'Последний день действия карты', 'Допустимая дата PostgreSQL', '2029-01-31'),
    ]),
    'transfers': ('Переводы между счетами', [
        ('transfer_id', 'BIGINT', 'PK', 'Идентификатор перевода', 'Весь диапазон BIGINT', '1'),
        ('created_by_client_id', 'BIGINT', 'NN; FK → clients.client_id', 'Клиент — инициатор перевода', 'Существующий client_id; владелец счёта списания', '1'),
        ('created_at', 'TIMESTAMPTZ', 'NN', 'Момент оформления перевода', 'Допустимая дата и время с часовым поясом', '2026-03-01 10:00:00+03'),
    ]),
    'postings': ('Проводки переводов', [
        ('posting_id', 'BIGINT', 'PK', 'Идентификатор проводки', 'Весь диапазон BIGINT', '1'),
        ('transfer_id', 'BIGINT', 'NN; FK → transfers.transfer_id; UNIQUE (transfer_id, direction)', 'Перевод', 'Существующий transfer_id', '1'),
        ('account_id', 'BIGINT', 'NN; FK → accounts.account_id', 'Счёт проводки', 'Существующий account_id', '1'),
        ('direction', 'VARCHAR(6)', "NN; CHECK direction IN ('debit','credit'); UNIQUE (transfer_id, direction)", 'Направление проводки', 'debit или credit', 'debit'),
        ('amount', 'NUMERIC(18,2)', 'NN; CHECK amount > 0', 'Сумма в валюте счёта', 'От 0.01 до 9999999999999999.99', '250.00'),
    ]),
    'loans': ('Кредиты клиентов', [
        ('loan_id', 'BIGINT', 'PK', 'Идентификатор кредита', 'Весь диапазон BIGINT', '1'),
        ('client_id', 'BIGINT', 'NN; FK → clients.client_id', 'Заёмщик', 'Существующий client_id', '1'),
        ('branch_id', 'BIGINT', 'NN; FK → branches.branch_id', 'Отделение оформления', 'Существующий branch_id', '1'),
        ('currency_id', 'BIGINT', 'NN; FK → currencies.currency_id', 'Валюта кредита и его платежей', 'Существующий currency_id', '1'),
        ('principal', 'NUMERIC(18,2)', 'NN; CHECK principal > 0', 'Первоначальная сумма кредита', 'От 0.01 до 9999999999999999.99', '100000.00'),
        ('issued_on', 'DATE', 'NN', 'Дата выдачи кредита', 'Допустимая дата PostgreSQL', '2026-01-15'),
    ]),
    'loan_payments': ('Факты кредитных платежей', [
        ('loan_payment_id', 'BIGINT', 'PK', 'Идентификатор платежа', 'Весь диапазон BIGINT', '1'),
        ('loan_id', 'BIGINT', 'NN; FK → loans.loan_id', 'Кредит', 'Существующий loan_id', '1'),
        ('amount', 'NUMERIC(18,2)', 'NN; CHECK amount > 0', 'Сумма в валюте кредита', 'От 0.01 до 9999999999999999.99', '5000.00'),
        ('paid_at', 'TIMESTAMPTZ', 'NN', 'Момент платежа', 'Допустимая дата и время с часовым поясом', '2026-02-15 12:00:00+03'),
    ]),
    'exchange_rates': ('Справочные курсы валют', [
        ('exchange_rate_id', 'BIGINT', 'PK', 'Идентификатор курса', 'Весь диапазон BIGINT', '1'),
        ('base_currency_id', 'BIGINT', 'NN; FK → currencies.currency_id; UNIQUE (base_currency_id, quote_currency_id, rate_date); CHECK base_currency_id <> quote_currency_id', 'Базовая валюта', 'Существующий currency_id; не равен валюте котировки', '2'),
        ('quote_currency_id', 'BIGINT', 'NN; FK → currencies.currency_id; UNIQUE (base_currency_id, quote_currency_id, rate_date); CHECK base_currency_id <> quote_currency_id', 'Валюта котировки', 'Существующий currency_id; не равен базовой валюте', '1'),
        ('rate_date', 'DATE', 'NN; UNIQUE (base_currency_id, quote_currency_id, rate_date)', 'Дата курса', 'Допустимая дата PostgreSQL', '2026-03-01'),
        ('rate', 'NUMERIC(18,6)', 'NN; CHECK rate > 0', 'Единиц валюты котировки за единицу базовой', 'От 0.000001 до 999999999999.999999', '90.500000'),
    ]),
}

relations = [
    ('branches', 'accounts', 'branch_id', '1', '0..N'),
    ('currencies', 'accounts', 'currency_id', '1', '0..N'),
    ('accounts', 'account_clients', 'account_id', '1', '1..N'),
    ('clients', 'account_clients', 'client_id', '1', '0..N'),
    ('accounts', 'cards', 'account_id', '1', '0..N'),
    ('clients', 'transfers', 'created_by_client_id', '1', '0..N'),
    ('transfers', 'postings', 'transfer_id', '1', '2'),
    ('accounts', 'postings', 'account_id', '1', '0..N'),
    ('clients', 'loans', 'client_id', '1', '0..N'),
    ('branches', 'loans', 'branch_id', '1', '0..N'),
    ('currencies', 'loans', 'currency_id', '1', '0..N'),
    ('loans', 'loan_payments', 'loan_id', '1', '0..N'),
    ('currencies', 'exchange_rates', 'base_currency_id', '1', '0..N'),
    ('currencies', 'exchange_rates', 'quote_currency_id', '1', '0..N'),
]

h = html.escape
parts = ['<!doctype html><html lang="ru"><head><meta charset="utf-8"><title>Словарь данных — вариант 17</title><style>']
parts.append('@page { size: A4 landscape; margin: 10mm; } body { font-family: Liberation Sans, sans-serif; font-size: 8pt; color: #172534; } h1 { font-size: 18pt; } h2 { font-size: 13pt; margin-top: 14pt; page-break-before: always; } table { width: 100%; border-collapse: collapse; table-layout: fixed; } th, td { border: 1px solid #aab9c6; padding: 4px; vertical-align: top; } th { background: #dae8f0; text-align: left; } tr { page-break-inside: avoid; } .field { width: 19%; } .desc { width: 15%; } .type { width: 10%; } .req { width: 7%; } .constraint { width: 22%; } .range { width: 16%; } .example { width: 11%; } code { font-size: 7pt; }')
parts.append('</style></head><body><h1>Словарь данных: банковские счета</h1><p>Практическое задание 1, вариант 17. Типы PostgreSQL. NN — NOT NULL; PK — первичный ключ; FK — внешний ключ. PK не допускает NULL. Поля без NN и PK допускают NULL. Примеры условны и не являются набором связанных строк.</p>')
parts.append('<p>Для суррогатных идентификаторов предусмотрен GENERATED ALWAYS AS IDENTITY; допустим весь диапазон BIGINT: от −9223372036854775808 до 9223372036854775807. Обычная генерация даёт положительные значения, но отдельный CHECK на положительность не задан; явное присвоение возможно с OVERRIDING SYSTEM VALUE. Типовые значения DATE/TIMESTAMPTZ — конечные даты и моменты; точные пределы и специальные значения определяются PostgreSQL. Даты без дополнительных ограничений не сравниваются с текущей датой. Указанные пределы NUMERIC относятся к конечным значениям; PostgreSQL также допускает NaN, поэтому для денежных полей и курса нужен CHECK значения &lt;&gt; \'NaN\'::numeric в дополнение к указанным проверкам.</p>')
parts.append('<p>Правила ON DELETE/ON UPDATE, индексы и межстрочные бизнес-правила приведены в design_notes.md. Групповые UNIQUE и CHECK перечислены у каждого участвующего поля, но создаются по одному на группу. В выражениях регулярных выражений справа от оператора ~ образец должен быть строковым литералом, например \'^[A-Z]{3}$\'.</p>')
for name, (purpose, fields) in T.items():
    parts.append(f'<h2>{h(name)} — {h(purpose)}</h2><table><thead><tr><th class="field">Таблица и поле</th><th class="desc">Назначение</th><th class="type">Тип и размер</th><th class="req">Обязательно</th><th class="constraint">Ключ / ограничение</th><th class="range">Допустимый диапазон</th><th class="example">Пример</th></tr></thead><tbody>')
    for field, typ, flags, desc, limits, example in fields:
        required = 'Нет' if flags == '?' else 'Да'
        constraint = '—' if flags == '?' else flags
        if typ.startswith('NUMERIC'):
            constraint += f"; CHECK {field} &lt;&gt; 'NaN'::numeric"
        parts.append('<tr>' + ''.join(f'<td>{x}</td>' for x in [f'<code>{h(name)}.{h(field)}</code>', h(desc), f'<code>{h(typ)}</code>', required, h(constraint).replace('&amp;lt;', '&lt;').replace('&amp;gt;', '&gt;'), h(limits), f'<code>{h(example)}</code>']) + '</tr>')
    parts.append('</tbody></table>')
parts.append('</body></html>')
(ROOT / 'data_dictionary.html').write_text(''.join(parts), encoding='utf-8')

W, H = 3100, 2060
positions = {
    'branches': (120, 230), 'currencies': (120, 1010),
    'clients': (950, 100), 'account_clients': (950, 460),
    'accounts': (1760, 160), 'cards': (2490, 100),
    'transfers': (950, 910), 'postings': (2490, 530),
    'loans': (1760, 1240), 'loan_payments': (2490, 1390),
    'exchange_rates': (950, 1600),
}
BW, HEADER, ROW = 520, 44, 31
boxes = {name: (x, y, BW, HEADER + ROW * len(T[name][1])) for name, (x, y) in positions.items()}

svg = cairo.SVGSurface(str(ROOT / 'erd.svg'), W, H)
c = cairo.Context(svg)
c.set_source_rgb(1, 1, 1)
c.paint()

def text(x, y, s, size=20, bold=False, color=(0.12, 0.18, 0.24)):
    c.select_font_face('DejaVu Sans Mono', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(size)
    c.set_source_rgb(*color)
    c.move_to(x, y)
    c.show_text(s)

edges = [
    ('branches', 'accounts', [(640, 300), (720, 300), (720, 180), (1690, 180), (1690, 260), (1760, 260)], '0..N'),
    ('currencies', 'accounts', [(640, 1060), (685, 1060), (685, 215), (1705, 215), (1705, 310), (1760, 310)], '0..N'),
    ('accounts', 'account_clients', [(1760, 370), (1650, 370), (1650, 520), (1470, 520)], '1..N'),
    ('clients', 'account_clients', [(1210, 268), (1210, 460)], '0..N'),
    ('accounts', 'cards', [(2280, 250), (2370, 250), (2370, 190), (2490, 190)], '0..N'),
    ('clients', 'transfers', [(980, 268), (910, 268), (910, 970), (950, 970)], '0..N'),
    ('transfers', 'postings', [(1470, 1010), (2390, 1010), (2390, 605), (2490, 605)], '2'),
    ('accounts', 'postings', [(2280, 330), (2440, 330), (2440, 690), (2490, 690)], '0..N'),
    ('clients', 'loans', [(1470, 235), (1560, 235), (1560, 1300), (1760, 1300)], '0..N'),
    ('branches', 'loans', [(400, 367), (400, 395), (780, 395), (780, 1190), (1670, 1190), (1670, 1370), (1760, 1370)], '0..N'),
    ('currencies', 'loans', [(640, 1120), (700, 1120), (700, 1210), (1640, 1210), (1640, 1430), (1760, 1430)], '0..N'),
    ('loans', 'loan_payments', [(2280, 1460), (2370, 1460), (2370, 1480), (2490, 1480)], '0..N'),
    ('currencies', 'exchange_rates', [(320, 1178), (320, 1650), (950, 1650)], '0..N'),
    ('currencies', 'exchange_rates', [(430, 1178), (430, 1710), (950, 1710)], '0..N'),
]

def circle(x, y, r=6):
    c.set_source_rgb(1, 1, 1)
    c.arc(x, y, r, 0, 2 * math.pi)
    c.fill_preserve()
    c.set_source_rgb(0.28, 0.36, 0.43)
    c.stroke()

def marker(endpoint, prior, kind):
    x, y = endpoint
    dx, dy = prior[0] - x, prior[1] - y
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    px, py = -uy, ux
    def bar(dist):
        cx, cy = x + ux * dist, y + uy * dist
        c.move_to(cx + px * 9, cy + py * 9)
        c.line_to(cx - px * 9, cy - py * 9)
        c.stroke()
    if kind in ('0..N', '1..N'):
        c.move_to(x, y)
        c.line_to(x + ux * 15 + px * 9, y + uy * 15 + py * 9)
        c.move_to(x, y)
        c.line_to(x + ux * 15 - px * 9, y + uy * 15 - py * 9)
        c.stroke()
        if kind == '0..N':
            circle(x + ux * 23, y + uy * 23)
        else:
            bar(22)
    else:
        bar(10)
        if kind == '2':
            bar(19)

for parent, child, points, cardinality in edges:
    c.set_source_rgb(0.28, 0.36, 0.43)
    c.set_line_width(2)
    c.move_to(*points[0])
    for point in points[1:]:
        c.line_to(*point)
    c.stroke()
    marker(points[0], points[1], '1')
    marker(points[-1], points[-2], cardinality)

for name, (x, y, width, height) in boxes.items():
    c.set_source_rgb(0.985, 0.992, 1)
    c.rectangle(x, y, width, height)
    c.fill_preserve()
    c.set_source_rgb(0.25, 0.36, 0.46)
    c.set_line_width(2)
    c.stroke()
    c.set_source_rgb(0.13, 0.27, 0.38)
    c.rectangle(x, y, width, HEADER)
    c.fill()
    text(x + 14, y + 29, name, 22, True, (1, 1, 1))
    for i, (field, typ, flags, *_rest) in enumerate(T[name][1]):
        tokens = []
        if 'PK' in flags:
            tokens.append('PK')
        if 'FK' in flags:
            tokens.append('FK')
        if 'NN' in flags:
            tokens.append('NN')
        if flags == '?':
            tokens.append('?')
        text(x + 12, y + HEADER + 22 + i * ROW, f"{'/'.join(tokens):<8} {field}  {typ}", 16)

svg.finish()

import subprocess
subprocess.run(['gdk-pixbuf-thumbnailer', '-s', str(W), str(ROOT / 'erd.svg'), str(ROOT / 'erd.png')], check=True)
