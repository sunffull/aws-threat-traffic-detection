from datetime import date
from pathlib import Path

from faker import Faker

SEED = 20261117
FIRST_USER_ID = 101
CUSTOMER_COUNT = 20
FICTIONAL_BANK_CODE = "999"
OUTPUT_PATH = Path(__file__).with_name("cnb_seed.sql")


def build_masked_rrn(fake):
    birth_date = fake.date_between_dates(date(1950, 1, 1), date(2005, 12, 31))
    is_male = fake.boolean()
    is_born_after_2000 = birth_date.year >= 2000
    gender_digit = (3 if is_born_after_2000 else 1) + (0 if is_male else 1)
    return birth_date.strftime("%y%m%d") + f"-{gender_digit}******", is_male


def build_customer_rows():
    fake = Faker("ko_KR")
    fake.seed_instance(SEED)
    rows = []
    for user_id in range(FIRST_USER_ID, FIRST_USER_ID + CUSTOMER_COUNT):
        rrn_masked, is_male = build_masked_rrn(fake)
        rows.append({
            "user_id": user_id,
            "first_name": fake.first_name_male() if is_male else fake.first_name_female(),
            "last_name": fake.last_name(),
            "user": f"cnb{user_id}",
            "acct_no": f"{FICTIONAL_BANK_CODE}-{fake.numerify('######-#####')}",
            "rrn_masked": rrn_masked,
        })
    return rows


def render_seed_sql(rows):
    values = ",\n".join(
        f"({row['user_id']}, '{row['first_name']}', '{row['last_name']}', '{row['user']}', "
        f"MD5(UUID()), NULL, NOW(), 0, '{row['acct_no']}', '{row['rrn_masked']}')"
        for row in rows
    )
    return (
        "SET NAMES utf8mb4;\n"
        "ALTER TABLE users ADD COLUMN IF NOT EXISTS acct_no varchar(20), "
        "ADD COLUMN IF NOT EXISTS rrn_masked varchar(14);\n"
        f"DELETE FROM users WHERE user_id >= {FIRST_USER_ID};\n"
        "INSERT INTO users (user_id, first_name, last_name, user, password, avatar, "
        "last_login, failed_login, acct_no, rrn_masked) VALUES\n"
        f"{values};\n"
    )


if __name__ == "__main__":
    OUTPUT_PATH.write_text(render_seed_sql(build_customer_rows()), encoding="utf-8", newline="\n")
