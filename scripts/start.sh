#!/usr/bin/env ash

cd /sopds || exit 1

echo "  waiting for the database at ${DB_HOST}:${DB_PORT} ..."
wait_pg.sh

if [ "$MIGRATE" = "True" ]; then
    python3 manage.py migrate || exit 1
fi

# A database counts as "new" until the first-start setup below has run completely.
# SOPDS_ROOT_LIB is the last value stored by that setup, so its presence marks a configured database
# (this also holds for a database that was restored from a dump of an older installation).
db_state() {
    python3 manage.py shell -c "
from constance.models import Constance
print('STATE=' + ('initialized' if Constance.objects.filter(key='SOPDS_ROOT_LIB').exists() else 'new'))
" 2>/dev/null | grep '^STATE=' | cut -d= -f2
}

state=$(db_state)
case "$state" in
    initialized)
        echo "  database is already configured, skipping the first-start setup"
        ;;
    new)
        echo "  new database, running the first-start setup..."
        python3 manage.py sopds_util setconf SOPDS_INPX_ENABLE "$SOPDS_INPX_ENABLE"
        python3 manage.py sopds_util setconf SOPDS_LANGUAGE "$SOPDS_LANGUAGE"

        #configure fb2converter for epub and mobi - https://github.com/rupor-github/fb2converter
        python3 manage.py sopds_util setconf SOPDS_FB2TOEPUB "convert/fb2c/fb2epub"
        python3 manage.py sopds_util setconf SOPDS_FB2TOMOBI "convert/fb2c/fb2mobi"

        #autocreate the superuser
        if [ -n "$SOPDS_SU_NAME" ] && [ -n "$SOPDS_SU_EMAIL" ] && [ -n "$SOPDS_SU_PASS" ]; then
            expect /sopds/superuser.exp
        fi
        python3 manage.py sopds_util clear

        # must stay the last step, see above
        python3 manage.py sopds_util setconf SOPDS_ROOT_LIB "$SOPDS_ROOT_LIB"
        ;;
    *)
        echo "  cannot determine the state of the database, giving up" >&2
        exit 1
        ;;
esac

#To start the Telegram-bot if it enabled
super_conf=/etc/supervisord.conf
if [ "$SOPDS_TMBOT_ENABLE" = "True" ]; then
    echo "  telegram enabled in variable..."
    if ! grep -q "telegram" "$super_conf"; then
        echo "  telegram config not found in $super_conf. Creating..."
        printf '\n[program:sopds_telegram]\ncommand=ash -c "wait_pg.sh && python3 manage.py sopds_telebot start"\ndirectory=/sopds\nautostart=true\nredirect_stderr=true\nstdout_logfile=/dev/stdout\nstdout_logfile_maxbytes=0\n' >> "$super_conf"
    fi
fi

if [ -n "$SOPDS_TELEBOT_API_TOKEN" ]; then
    echo "  telegram api token variable found. Adding token in app..."
    python3 manage.py sopds_util setconf SOPDS_TELEBOT_API_TOKEN "$SOPDS_TELEBOT_API_TOKEN" >/dev/null 2>&1
fi

if [ -n "$SOPDS_TELEGRAM_USER_NAME" ]; then
    echo "  telegram user name variable found. Adding telegram username $SOPDS_TELEGRAM_USER_NAME to sopds database..."
    python3 manage.py createsuperuser --username "$SOPDS_TELEGRAM_USER_NAME" --noinput --email "$SOPDS_TELEGRAM_USER_NAME"@gmail.com >/dev/null 2>&1 || true
fi

echo "  Configuration finished. Starting app..."

exec "$@"
