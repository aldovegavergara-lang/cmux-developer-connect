/* Included only in the private macOS build of tmux's input.c. Observe
 * complete desktop-notification OSCs. No content is forwarded or saved. */
/* libnotify cannot reliably post from the forked tmux server. Use tmux's
 * own job lifecycle, an absolute executable and fixed arguments, no shell. */
static int telar_queued;

static void
telar_wake(__unused int fd, __unused short events, __unused void *data)
{
	char *argv[] = { "/usr/bin/notifyutil", "-z", "0", "-p", "cl.telarmux.events" };

	telar_queued = 0;
	job_run(NULL, 5, argv, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 0, -1, -1);
}

static void
telar_notify(struct window_pane *wp, const char *s)
{
	const char *kind = "notice", *body;
	struct timeval now, delay = { 0, 150000 };
	int codex = 0;

	if (wp == NULL)
		return;
	if (strncmp(s, "777;notify;", 11) == 0) {
		s += 11;
		codex = strncmp(s, "Codex;", 6) == 0;
		body = strchr(s, ';');
		if (body == NULL)
			return;
		body++;
	} else if (strncmp(s, "9;", 2) == 0) {
		body = s + 2;
		/* OSC 9;N;... includes progress updates, not desktop alerts. */
		if (isdigit((unsigned char)body[0]) && body[1] == ';')
			return;
	} else
		return;
	if (*body == '\0' || *body == '\a' || *body == '\033')
		return;
	if (strncmp(body, "Approval requested", 18) == 0 ||
	    strncmp(body, "Codex wants to edit ", 20) == 0 ||
	    strncmp(body, "Permission required", 19) == 0)
		kind = "permission";
	else if (strncmp(body, "Question:", 9) == 0 ||
	    strncmp(body, "Plan mode prompt:", 17) == 0)
		kind = "question";
	else if (codex || strncmp(body, "Agent turn complete", 19) == 0)
		kind = "done";
	gettimeofday(&now, NULL);
	options_set_string(wp->options, "@telar-event", 0, "%s:%lld%06ld",
	    kind, (long long)now.tv_sec, (long)now.tv_usec);
	if (!telar_queued && event_once(-1, EV_TIMEOUT, telar_wake, NULL, &delay) == 0)
		telar_queued = 1;
}
