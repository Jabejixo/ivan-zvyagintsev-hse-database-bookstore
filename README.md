# Интернет-магазин книг

Практическая работа по базам данных. [Отчёт в PDF](<Звягинцев_И_К_Итоговое_задание.pdf>)

## Запуск

Из корня проекта выполните `docker compose up -d --wait`. При первом запуске PostgreSQL создаст схему и загрузит примеры заказов.

Откройте [pgAdmin](http://127.0.0.1:5050) и войдите как `student@example.com` с паролем `student_local`. Выберите сервер **Bookstore PostgreSQL** и базу `bookstore`. Пароль пользователя базы `student` тот же.

Чтобы увидеть результаты запросов и план выполнения, запустите:

```sh
docker compose exec -T postgres psql -U student -d bookstore -f /docker-entrypoint-initdb.d/03_analysis.sql
```

Выполнил Иван Звягинцев
