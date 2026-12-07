do $$
begin

    -- Очистка для повторного запуска
    begin

        drop table if exists fact_personnel cascade;
        drop table if exists fact_sales cascade;
        drop table if exists dim_shifts cascade;
        drop table if exists dim_jobs cascade;
        drop table if exists dim_payment_types cascade;

    end;


    -- Недостающий ресурс должностей
    begin

        create sequence seq_dim_jobs;

        create table dim_jobs
        (
            id              bigint default nextval('public.seq_dim_jobs') not null,
            external_id     bigint not null,
            name            text not null,
            rate_per_hour   numeric(18,2) not null,
            date_add        timestamp default now()
        );
        alter sequence seq_dim_jobs owned by dim_jobs.id;
        comment on table dim_jobs                   is 'Ресурс: должности и почасовые ставки';
        comment on column dim_jobs.id               is 'Код должности';
        comment on column dim_jobs.external_id      is 'Код должности в исходной базе MSSQL';
        comment on column dim_jobs.name             is 'Название должности';
        comment on column dim_jobs.rate_per_hour    is 'Почасовая ставка для расчёта расходов на зарплату';
        comment on column dim_jobs.date_add         is 'Дата добавления записи';

        alter table dim_jobs add constraint pk_dim_jobs primary key (id);

        exception when others then
            raise;
    end;


    -- Недостающий ресурс типов оплаты
    begin

        create sequence seq_dim_payment_types;

        create table dim_payment_types
        (
            id          bigint default nextval('public.seq_dim_payment_types') not null,
            external_id bigint not null,
            name        text not null,
            date_add    timestamp default now()
        );
        alter sequence seq_dim_payment_types owned by dim_payment_types.id;
        comment on table dim_payment_types              is 'Ресурс: типы оплаты';
        comment on column dim_payment_types.id          is 'Код типа оплаты';
        comment on column dim_payment_types.external_id is 'Код типа оплаты в исходной базе MSSQL';
        comment on column dim_payment_types.name        is 'Название типа оплаты';
        comment on column dim_payment_types.date_add    is 'Дата добавления записи';

        alter table dim_payment_types add constraint pk_dim_payment_types primary key (id);

        exception when others then
            raise;
    end;


    -- Недостающий ресурс рабочих смен (нужен для подсчёта смен)
    begin

        create sequence seq_dim_shifts;

        create table dim_shifts
        (
            id          bigint default nextval('public.seq_dim_shifts') not null,
            external_id bigint not null,
            employee_id bigint not null,
            job_id      bigint not null,
            date_start  timestamp not null,
            date_end    timestamp,
            date_add    timestamp default now()
        );
        alter sequence seq_dim_shifts owned by dim_shifts.id;
        comment on table dim_shifts                 is 'Ресурс: рабочие смены сотрудников';
        comment on column dim_shifts.id             is 'Код смены';
        comment on column dim_shifts.external_id    is 'Код смены в исходной базе MSSQL';
        comment on column dim_shifts.employee_id    is 'Код сотрудника (ресурс dim_employees)';
        comment on column dim_shifts.job_id         is 'Код должности (ресурс dim_jobs)';
        comment on column dim_shifts.date_start     is 'Дата и время открытия смены';
        comment on column dim_shifts.date_end       is 'Дата и время закрытия смены';
        comment on column dim_shifts.date_add       is 'Дата добавления записи';

        alter table dim_shifts add constraint pk_dim_shifts primary key (id);
        alter table dim_shifts add constraint fk_dim_shifts_employee
            foreign key (employee_id) references dim_employees (id);
        alter table dim_shifts add constraint fk_dim_shifts_job
            foreign key (job_id) references dim_jobs (id);

        exception when others then
            raise;
    end;


    -- Таблица фактов продаж
    begin

        create sequence seq_fact_sales;

        create table fact_sales
        (
            id              bigint default nextval('public.seq_fact_sales') not null,
            company_id      bigint not null,
            storage_id      bigint not null,
            payment_type_id bigint not null,
            operation       text not null,
            amount          numeric(18,2) not null,
            bank_commission numeric(18,2) not null,
            time_id         bigint not null
        );
        alter sequence seq_fact_sales owned by fact_sales.id;
        comment on table fact_sales                     is 'Факт: помесячные итоги продаж и возвратов по типам оплаты';
        comment on column fact_sales.id                 is 'Код факта продажи';
        comment on column fact_sales.company_id         is 'Код организации (ресурс dim_companies)';
        comment on column fact_sales.storage_id         is 'Код склада (ресурс dim_storages)';
        comment on column fact_sales.payment_type_id    is 'Код типа оплаты (ресурс dim_payment_types)';
        comment on column fact_sales.operation          is 'Операция: Продажа или Возврат';
        comment on column fact_sales.amount             is 'Сумма операции, возврат определяется полем operation';
        comment on column fact_sales.bank_commission    is 'Комиссия банка по безналичной оплате';
        comment on column fact_sales.time_id            is 'Код месяца операции (ресурс dim_time)';

        alter table fact_sales add constraint pk_fact_sales primary key (id);
        alter table fact_sales add constraint fk_fact_sales_company
            foreign key (company_id) references dim_companies (id);
        alter table fact_sales add constraint fk_fact_sales_storage
            foreign key (storage_id) references dim_storages (id);
        alter table fact_sales add constraint fk_fact_sales_payment_type
            foreign key (payment_type_id) references dim_payment_types (id);
        alter table fact_sales add constraint fk_fact_sales_time
            foreign key (time_id) references dim_time (id);
        alter table fact_sales add constraint chk_fact_sales_operation
            check (operation in ('Продажа', 'Возврат'));

        exception when others then
            raise;
    end;


    -- Таблица фактов персонала
    begin

        create sequence seq_fact_personnel;

        create table fact_personnel
        (
            id              bigint default nextval('public.seq_fact_personnel') not null,
            employee_id     bigint not null,
            job_id          bigint not null,
            shifts_count    integer not null,
            working_hours   numeric(10,2) not null,
            time_id         bigint not null
        );
        alter sequence seq_fact_personnel owned by fact_personnel.id;
        comment on table fact_personnel                 is 'Факт: помесячное число смен и отработанных часов сотрудника';
        comment on column fact_personnel.id             is 'Код факта работы персонала';
        comment on column fact_personnel.employee_id    is 'Код сотрудника (ресурс dim_employees)';
        comment on column fact_personnel.job_id         is 'Код должности (ресурс dim_jobs)';
        comment on column fact_personnel.shifts_count   is 'Количество закрытых смен за месяц';
        comment on column fact_personnel.working_hours  is 'Суммарная продолжительность закрытых смен за месяц в часах';
        comment on column fact_personnel.time_id        is 'Код месяца работы (ресурс dim_time)';

        alter table fact_personnel add constraint pk_fact_personnel primary key (id);
        alter table fact_personnel add constraint fk_fact_personnel_employee
            foreign key (employee_id) references dim_employees (id);
        alter table fact_personnel add constraint fk_fact_personnel_job
            foreign key (job_id) references dim_jobs (id);
        alter table fact_personnel add constraint fk_fact_personnel_time
            foreign key (time_id) references dim_time (id);

        exception when others then
            raise;
    end;

end $$;