"""Локальный просмотр заказов и сверка продаж с аналитической витриной."""
from decimal import Decimal
from html import escape
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import re
import subprocess
from urllib.parse import parse_qs, urlencode, urlsplit

HERE = Path(__file__).resolve().parent
QUERY = (HERE / "dashboard.sql").read_text(encoding="utf-8")
CSS = (HERE / "style.css").read_text(encoding="utf-8")
STATUS = {"new": "Новый", "paid": "Оплачен", "shipped": "Отправлен", "delivered": "Доставлен",
          "cancelled": "Отменён", "succeeded": "Проведён", "failed": "Отклонён",
          "refunded": "Возврат", "pending": "Ожидает"}


def money(value):
    return f"{value:,.2f}".replace(",", " ").replace(".", ",")


def label(value):
    return escape(STATUS.get(value, value or "Нет записи"))


def read_snapshot(month, selected):
    command = ["docker", "compose", "exec", "-T", "-e", "PGCLIENTENCODING=UTF8", "-e", "PGOPTIONS=-c default_transaction_read_only=on",
               "postgres", "psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-U", "student", "-d", "bookstore",
               "-v", f"month={month}", "-v", f"selected={selected}"]
    result = subprocess.run(command, input=QUERY, cwd=HERE.parent, encoding="utf-8", capture_output=True,
                            timeout=12, check=True)
    return json.loads(result.stdout, parse_float=Decimal)


def render(data, month):
    def link(**params):
        return "?" + escape(urlencode(params))

    months = "".join(f'<option {"selected" if m == month else ""}>{escape(m)}</option>'
                     for m in data["months"] or [])
    selected = data["card"]
    orders = []
    for order in data["orders"] or []:
        number = order["order_id"]
        current = ' aria-current="true"' if selected and selected["order_id"] == number else ""
        orders.append(f'<a class="order" href="{link(month=month, order=number)}"{current}>'
                      f'<b>№ {number}</b><span>{escape(order["full_name"])}<small>{escape(order["ordered_on"])}'
                      f' · {label(order["status"])}</small></span><strong>{money(order["amount"])}</strong></a>')
    detail = "<p>Выберите заказ из списка.</p>"
    if selected:
        rows = []
        for line in data["lines"] or []:
            fact = money(line["fact"]) if line["fact"] is not None else "—"
            rows.append(f'<tr><td>{escape(line["title"])}</td><td>{line["quantity"]}</td>'
                        f'<td>{money(line["unit_price"])}</td><td>{money(line["amount"])}</td><td>{fact}</td></tr>')
        detail = (f'<h2>Заказ № {selected["order_id"]}</h2><p>{escape(selected["full_name"])} · '
                  f'{label(selected["status"])}</p><div class="scroll"><table><thead><tr><th>Книга</th><th>Шт.</th>'
                  f'<th>Цена, ₽</th><th>Сумма, ₽</th><th>В витрине, ₽</th></tr></thead><tbody>{"".join(rows)}</tbody>'
                  f'</table></div><p>Платёж: {label(selected["payment"])}. Трек доставки: '
                  f'{escape(selected["tracking_code"] or "не присвоен")}.</p>')
    categories = data["categories"] or []
    maximum = max((c["revenue"] for c in categories), default=0) or 1
    bars = "".join(f'<div class="bar"><span>{escape(c["category_name"])}</span><b>{money(c["revenue"])} ₽</b>'
                   f'<meter min="0" max="{maximum}" value="{c["revenue"]}"></meter></div>' for c in categories)
    delta = data["fact"] - data["recognized"]
    return f"""<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Книжный магазин · Реестр продаж</title><style>{CSS}</style><main><header><span>Книжный магазин</span>
<form><label>Период <select name="month"><option value="">Все месяцы</option>{months}</select></label>
<button>Применить</button></form></header><h1>Реестр продаж</h1>
<div class="metrics"><section><small>Заказы в периоде</small><strong>{data['count']}</strong></section>
<section><small>Продажи по позициям</small><strong>{money(data['recognized'])} ₽</strong></section>
<section><small>Витрина продаж</small><strong>{money(data['fact'])} ₽</strong></section>
<section><small>Расхождение</small><strong>{money(delta)} ₽</strong></section></div>
<div class="grid"><section><h2>Заказы</h2>{''.join(orders) or '<p>Нет заказов за период.</p>'}
{'<small>Показаны первые 100 заказов.</small>' if data['count'] > 100 else ''}</section>
<section>{detail}</section></div><section><h2>Выручка по категориям</h2>{bars or '<p>За период нет признанных продаж.</p>'}
<p>В выручку входят оплаченные, отправленные и доставленные заказы. Витрина учитывает историческую цену позиции.</p>
</section></main></html>"""


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        parts = urlsplit(self.path)
        if parts.path != "/":
            self.send_error(404)
            return
        query = parse_qs(parts.query)
        month = query.get("month", [""])[0]
        selected = query.get("order", [""])[0]
        if (month and not re.fullmatch(r"[0-9]{4}-(0[1-9]|1[0-2])", month)) or (
                selected and not re.fullmatch(r"[1-9][0-9]{0,17}", selected)):
            self.send_error(400)
            return
        try:
            page = render(read_snapshot(month, selected), month)
            code = 200
        except (OSError, subprocess.SubprocessError):
            page = '<meta charset="utf-8"><p>База недоступна. Проверьте запуск стенда командой docker compose ps.</p>'
            code = 503
        body = page.encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    print("Книжный магазин: http://127.0.0.1:4174", flush=True)
    ThreadingHTTPServer(("127.0.0.1", 4174), Handler).serve_forever()
