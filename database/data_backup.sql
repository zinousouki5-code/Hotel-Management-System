--
-- PostgreSQL database dump
--

\restrict mW496BdUvfT0WrdVV5m0gcafTAjPg8SJlojB9aMP9zydo7GanTpBiwDIibIaWuA

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: external_customer; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.external_customer (external_customer_id, first_name, last_name, phone, email) FROM stdin;
16	Karim	Mansouri	0550000003	karim.test@example.com
\.


--
-- Data for Name: guest; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.guest (guest_id, first_name, last_name, email, phone, nationality, identity_number, address) FROM stdin;
21	Sara	Ali	sara.test@example.com	0550000002	Algerian	\N	\N
20	Ahmed	Benali	ahmed.test@example.com	0550000001	Algerian	\N	("Rue Didouche Mourad",Constantine,25000,Algeria)
\.


--
-- Data for Name: reservation; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.reservation (reservation_id, guest_id, booking_date, reservation_status) FROM stdin;
20	20	2026-11-28	confirmed
21	21	2026-11-28	confirmed
\.


--
-- Data for Name: room_type; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.room_type (room_type_id, type_name, description, max_capacity, base_price) FROM stdin;
16	Single	Single room for one guest	1	5000.00
17	Double	Double room for two guests	2	8000.00
18	Suite	Suite room for up to four guests	4	15000.00
\.


--
-- Data for Name: room; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.room (room_id, room_number, floor_number, room_type_id, room_status, is_active) FROM stdin;
18	202	2	16	ready	t
19	101	1	16	ready	t
20	103	1	17	ready	t
21	102	1	17	ready	t
22	201	2	18	ready	t
\.


--
-- Data for Name: reservation_room; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.reservation_room (reservation_room_id, reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price, reservation_status) FROM stdin;
18	20	19	2026-12-01	2026-12-04	5000.00	confirmed
19	21	21	2026-12-05	2026-12-07	8000.00	confirmed
\.


--
-- Data for Name: guest_stay; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.guest_stay (stay_id, reservation_room_id, actual_check_in, actual_check_out, stay_status) FROM stdin;
7	18	2026-12-01 14:00:00	\N	active
8	19	2026-12-05 14:00:00	\N	active
\.


--
-- Data for Name: hotel_service; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.hotel_service (service_id, service_name, description, service_price, is_available) FROM stdin;
8	Room Cleaning	Daily room cleaning service	500.00	t
\.


--
-- Data for Name: staff; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.staff (staff_id, first_name, last_name, email, phone, job_title, is_active, languages) FROM stdin;
1	Test	Employee	\N	\N	Receptionist	t	{Arabic,English,French}
2	Second	Employee	\N	\N	Housekeeping	t	{Arabic,French}
\.


--
-- Data for Name: restaurant_order; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.restaurant_order (order_id, stay_id, external_customer_id, handled_by_staff_id, order_date, order_status, order_type) FROM stdin;
19	\N	16	\N	2026-11-28 10:50:34.686977	served	external
20	\N	16	1	2026-11-28 14:18:46.568164	ready	takeaway
\.


--
-- Data for Name: invoice; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.invoice (invoice_id, stay_id, external_customer_id, external_order_id, invoice_date, total_amount, invoice_status) FROM stdin;
23	7	\N	\N	2026-11-28	15000.00	paid
24	\N	16	19	2026-11-28	2400.00	issued
\.


--
-- Data for Name: menu_category; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.menu_category (category_id, category_name, description) FROM stdin;
10	Main Dishes	Main dishes served in the hotel restaurant
\.


--
-- Data for Name: menu_item; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.menu_item (item_id, category_id, item_name, description, price, is_available) FROM stdin;
12	10	Grilled Chicken	Grilled chicken served with rice	1200.00	t
\.


--
-- Data for Name: order_item; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.order_item (order_item_id, order_id, item_id, quantity, unit_price) FROM stdin;
16	19	12	2	1200.00
\.


--
-- Data for Name: service_request; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.service_request (request_id, stay_id, service_id, assigned_staff_id, request_date, quantity, request_status, unit_price) FROM stdin;
3	7	8	1	2026-11-28 14:31:03.19622	1	pending	500.00
4	8	8	2	2026-11-28 14:31:03.19622	1	pending	500.00
\.


--
-- Data for Name: invoice_item; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.invoice_item (invoice_item_id, invoice_id, reservation_room_id, order_item_id, request_id, description, item_type, quantity, unit_price, line_total) FROM stdin;
20	23	18	\N	\N	Room accommodation - 3 nights	accommodation	3	5000.00	15000.00
21	24	\N	16	\N	Grilled Chicken - Restaurant Order	restaurant	2	1200.00	2400.00
\.


--
-- Data for Name: payment; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.payment (payment_id, invoice_id, payment_date, amount, payment_method, payment_status) FROM stdin;
17	23	2026-11-28 10:38:43.007431	6000.00	cash	completed
18	23	2026-11-28 10:39:23.522346	9000.00	cash	completed
\.


--
-- Name: external_customer_external_customer_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.external_customer_external_customer_id_seq', 16, true);


--
-- Name: guest_guest_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.guest_guest_id_seq', 22, true);


--
-- Name: guest_stay_stay_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.guest_stay_stay_id_seq', 10, true);


--
-- Name: hotel_service_service_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.hotel_service_service_id_seq', 8, true);


--
-- Name: invoice_invoice_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.invoice_invoice_id_seq', 27, true);


--
-- Name: invoice_item_invoice_item_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.invoice_item_invoice_item_id_seq', 21, true);


--
-- Name: menu_category_category_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.menu_category_category_id_seq', 10, true);


--
-- Name: menu_item_item_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.menu_item_item_id_seq', 12, true);


--
-- Name: order_item_order_item_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.order_item_order_item_id_seq', 16, true);


--
-- Name: payment_payment_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.payment_payment_id_seq', 21, true);


--
-- Name: reservation_reservation_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.reservation_reservation_id_seq', 31, true);


--
-- Name: reservation_room_reservation_room_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.reservation_room_reservation_room_id_seq', 29, true);


--
-- Name: restaurant_order_order_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.restaurant_order_order_id_seq', 20, true);


--
-- Name: room_room_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.room_room_id_seq', 22, true);


--
-- Name: room_type_room_type_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.room_type_room_type_id_seq', 18, true);


--
-- Name: service_request_request_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.service_request_request_id_seq', 100004, true);


--
-- Name: staff_staff_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.staff_staff_id_seq', 20002, true);


--
-- PostgreSQL database dump complete
--

\unrestrict mW496BdUvfT0WrdVV5m0gcafTAjPg8SJlojB9aMP9zydo7GanTpBiwDIibIaWuA

