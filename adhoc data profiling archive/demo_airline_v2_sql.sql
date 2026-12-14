/*
@9:42 AM Thursday, September 24, 2026	Analytics Build_v2

*/

-- Date Range of Bookings in schema Bookings

SELECT
    MIN(DATE_TRUNC('month', book_date)::date) AS earliest_booking_date,
    MAX(DATE_TRUNC('month', book_date)::date) AS most_recent_booking_date
FROM demo_2y.bookings.bookings;

/*
earliest_booking_date	most_recent_booking_date
2025-08-01				2027-08-01
*/

-- # of Bookings by month/year

SELECT
    DATE_TRUNC('month', book_date)::date AS booking_month,
    COUNT(book_ref)                   AS booking_count
FROM demo_2y.bookings.bookings
GROUP BY DATE_TRUNC('month', book_date)
ORDER BY booking_month;

-- Drop tables created in v1

DROP TABLE IF EXISTS demo_2y.bookings.booking_1_plus_tkt;
DROP TABLE IF EXISTS demo_2y.bookings.booking_1_plus_tkt2;
DROP TABLE IF EXISTS demo_2y.bookings.booking_1_plus_tkt3;
DROP TABLE IF EXISTS demo_2y.bookings.booking_1tkt;
DROP TABLE IF EXISTS demo_2y.bookings.routes_ext;
DROP TABLE IF EXISTS demo_2y.bookings.routes_to_MCO;
DROP TABLE IF EXISTS demo_2y.bookings.aircraft_config;
DROP TABLE IF EXISTS demo_2y.bookings.bookings_tix_MCO;

-- Get row counts all tables in 'demo_2y'

select * FROM
(SELECT 'airplanes_data' as table_name, count(*) as row_count FROM demo_2y.bookings.airplanes_data
UNION ALL
SELECT 'airports_data' as table_name, count(*) as row_count FROM demo_2y.bookings.airports_data
UNION ALL
SELECT 'boarding_passes' as table_name, count(*) as row_count FROM demo_2y.bookings.boarding_passes
UNION ALL
SELECT 'bookings' as table_name, count(*) as row_count FROM demo_2y.bookings.bookings
UNION ALL
SELECT 'flights' as table_name, count(*) as row_count FROM demo_2y.bookings.flights
UNION ALL
SELECT 'routes' as table_name, count(*) as row_count FROM demo_2y.bookings.routes
UNION ALL
SELECT 'seats' as table_name, count(*) as row_count FROM demo_2y.bookings.seats
UNION ALL
SELECT 'segments' as table_name, count(*) as row_count FROM demo_2y.bookings.segments
UNION ALL
SELECT 'tickets' as table_name, count(*) as row_count FROM demo_2y.bookings.tickets
UNION ALL
SELECT 'timetable' as table_name, count(*) as row_count FROM demo_2y.bookings.timetable) a
order by table_name
;

-- Note: 'timetable' is a view. Convert to table and migrate to Databricks volume as a csv.

CREATE TABLE demo_2y.bookings.tbl_timetable AS 
SELECT * FROM demo_2y.bookings.timetable;

SELECT tablename FROM pg_tables WHERE schemaname = 'bookings';
/*
demo_2y
table_name			row_count
airplanes_data		10
airports_data		5,501
boarding_passes		26,299,160
bookings			9,706,657
flights				135,571
routes				7,242
seats				1,741
segments			27,580,257
tickets				21,095,265
timetable			135,571

*/

/* 
Get sample rows from each table + datatypes for each

*/

select * from demo_2y.bookings.airplanes_data;
SELECT * from demo_2y.bookings.airports_data order by random() limit 20;
SELECT * from demo_2y.bookings.boarding_passes order by random() limit 20;
SELECT * from demo_2y.bookings.bookings order by random() limit 20;
SELECT * from demo_2y.bookings.flights order by random() limit 20;
SELECT * from demo_2y.bookings.routes order by random() limit 20;
SELECT * from demo_2y.bookings.seats order by random() limit 20;
SELECT * from demo_2y.bookings.segments order by random() limit 20;
SELECT * from demo_2y.bookings.tickets order by random() limit 20;
SELECT * from demo_2y.bookings.timetable order by random() limit 20;

-- # of bookings w/ 2+ tickets + total tickets in bookings by month/year

DROP TABLE IF EXISTS demo_2y.bookings.booking_1_plus_tkt;
CREATE TABLE demo_2y.bookings.booking_1_plus_tkt as

WITH booking_ticket_counts AS (
    SELECT
        b.book_ref,
		DATE_TRUNC('month', b.book_date)::date AS booking_month,
        COUNT(t.ticket_no) AS ticket_count
    FROM demo_2y.bookings.bookings b
    JOIN demo_2y.bookings.tickets t
        ON t.book_ref = b.book_ref
    GROUP BY 1,2
    HAVING COUNT(t.ticket_no) >= 2
)
SELECT
	booking_month,
    COUNT(book_ref) AS bookings_with_2plus_tickets,
    SUM(ticket_count) AS total_tickets_in_those_bookings
FROM booking_ticket_counts
GROUP BY 1;
-- ORDER BY booking_month;

select * from demo_2y.bookings.booking_1_plus_tkt
order by booking_month
;

-- # of booking for 1 ticket by monthy/year.

DROP TABLE IF EXISTS demo_2y.bookings.booking_1tkt;
CREATE TABLE demo_2y.bookings.booking_1tkt AS

WITH booking_ticket_counts AS (
    SELECT
        b.book_ref,
        DATE_TRUNC('month', b.book_date)::date AS booking_month,
        COUNT(t.ticket_no) AS ticket_count
    FROM demo_2y.bookings.bookings b
    JOIN demo_2y.bookings.tickets t
        ON t.book_ref = b.book_ref -- b:t > 1:Many
    GROUP BY 1,2
	HAVING COUNT(t.ticket_no) < 2
)
SELECT
    booking_month,
    COUNT(*) AS bookings_with_1_ticket
FROM booking_ticket_counts
GROUP BY 1;
-- ORDER BY booking_month;

select * from demo_2y.bookings.booking_1tkt
ORDER BY booking_month;

-- Validate Total # of tickets purchased

WITH booking_ticket_counts AS (
    SELECT
		book_ref,
		ticket_no
    FROM demo_2y.bookings.tickets
    GROUP BY 1,2
)

select 'bookings_1plus_tickets' as booking_type
,sum(count_tix) as count_tix

from

(select book_ref
,count(ticket_no) as count_tix

from booking_ticket_counts
group by 1
having count(ticket_no) > 1) a

UNION ALL

select 'bookings_1ticket' as booking_type
,sum(count_tix) as count_tix

from

(select book_ref
,count(ticket_no) as count_tix

from booking_ticket_counts
group by 1
having count(ticket_no) = 1) a

/*

booking_type			count_tix
bookings_1plus_tickets	18,259,197
bookings_1ticket		2,836,068

*/

/*

Prompt: 

You are an expert postgresql SQL developer. Write the SQL query in postgresql syntax that creates a table derived from 'routes' that includes these 4 additional columns and call it 'routes_ext'

These additional columns should be populated as follows. First column calculates # of days/months indicated in 'validity' and populates column 'days_gap'. 2nd column should derive its value based on sorting the routes table by route_no and validity and be named 'suspend_start' and will be populated with the day after the previous validity period ends. Then 3rd column named 'suspend_end' will be populated with the day before the following validity period starts.

For example, refer to routes tab w/ 20 row sample of route_no's w/ > 1 row for validity with column datatype format 'tstzrange — Range of timestamp with time zone'... Route 'PG0244' with validity value of '["2025-10-31 19:00:00-05","2025-11-30 18:00:00-06")' is contiguous with previous period '["2025-09-30 19:00:00-05","2025-10-31 19:00:00-05")'. Add a 4th column called 'contiguous_ind' and populate 1 if row value for validity is contiguous with the previous row value in tstzrange format and 0 if there is a gap. If 'contiguous_ind' is 0 then 'suspend_start' and 'suspend_end' should be blank or null, and if the value is 1 then 'suspend_start' and 'suspend_end' should always be populated with the associated tstz value in date/time/timezone format.

Write the SQL query in postgresql syntax that creates a table derived from 'routes' that includes these 3 additional columns and call it 'routes_ext'

*/

-- Clear 'aborted transaction' with rollback;

rollback;

DROP TABLE IF EXISTS demo_2y.bookings.routes_ext;

CREATE TABLE demo_2y.bookings.routes_ext AS
WITH ordered_routes AS
(
    SELECT
        r.*,

        LAG(validity) OVER
        (
            PARTITION BY route_no
            ORDER BY lower(validity)
        ) AS prev_validity,

        LEAD(validity) OVER
        (
            PARTITION BY route_no
            ORDER BY lower(validity)
        ) AS next_validity

    FROM demo_2y.bookings.routes r
)
SELECT
	o.route_no
	,o.validity
	,o.departure_airport
	,o.arrival_airport
	,o.airplane_code
	,o.days_of_week
	,o.scheduled_time
	,o.duration

    /* Length of validity period in days */
    ,EXTRACT(EPOCH FROM (upper(o.validity) - lower(o.validity))) / 86400.0
        AS days_valid

	/* Contiguous with previous validity period - CORRECTED*/
	,CASE
		WHEN prev_validity IS NOT NULL
		 AND lower(o.validity) = upper(o.prev_validity)
		THEN 1
		ELSE 0
	END AS contiguous_ind

	,CASE
		WHEN prev_validity IS NOT NULL
		 AND lower(o.validity) > upper(o.prev_validity)
		THEN upper(o.prev_validity) + INTERVAL '1 day'
	END AS suspend_start

	,CASE
		WHEN prev_validity IS NOT NULL
		 AND lower(o.validity) > upper(o.prev_validity)
		THEN lower(o.validity) - INTERVAL '1 day'
	END AS suspend_end
	,EXTRACT(EPOCH FROM 
		(CASE
		WHEN prev_validity IS NOT NULL
		 AND lower(o.validity) > upper(o.prev_validity)
		THEN lower(o.validity) - INTERVAL '1 day'
		END) -
		(CASE
		WHEN prev_validity IS NOT NULL
		 AND lower(o.validity) > upper(o.prev_validity)
		THEN upper(o.prev_validity) + INTERVAL '1 day'
		END)) / 86400.0 as days_suspended	

FROM ordered_routes o;

/*
Write an update query in postgresql format that updates the 'contiguous_ind' value to 1 where 'validity' = MIN('validity') for each route_no

For later comparisons evaluating demand trends between scheduled routes, the goal is for every route and validity combination with contiguous_ind of 1 to have suspend_start and suspend_end values of NULL and where contiguous_ind = 0 suspend_start/suspend_date should be populated with valid timestamptz value. This is to maintain consistency.

*/

UPDATE demo_2y.bookings.routes_ext re
SET contiguous_ind = 1
WHERE (re.route_no, lower(re.validity)::date) IN (
    SELECT route_no,
           MIN(lower(validity)::date)
    FROM demo_2y.bookings.routes_ext
    GROUP BY route_no
);

select * from demo_2y.bookings.routes_ext
order by route_no, validity
;

select count(*) from demo_2y.bookings.routes_ext;

select * from demo_2y.bookings.routes_ext
order by route_no, validity
;

-- Quick validation (ticket:flight_id > 1:1 or 1:Many?)

select 'tickets_to_flights_1+' as ticket_type
,count(*) as count_flight_segments
from
(select ticket_no
,count(flight_id) as count_flight_segments

from demo_2y.bookings.segments
group by 1
having count(flight_id) > 1) a

UNION ALL

select 'tickets_to_flights_1' as ticket_type
,count(*) as count_flight_segments
from
(select ticket_no
,count(flight_id) as count_flight_segments

from demo_2y.bookings.segments
group by 1
having count(flight_id) < 2) a
;

/*
ticket_type				count_flight_segments
tickets_to_flights_1	16,840,546
tickets_to_flights_1+	4,254,719

*/

-- Get # of tickets sold by the count of flight segments for each ticket

select a.count_flight_segments
,count(ticket_no) as count_tickets_by_segment

from

(
select ticket_no
,count(flight_id) as count_flight_segments

from demo_2y.bookings.segments
group by 1
-- having count(flight_id) > 1
) a
group by 1
order by count_flight_segments desc
;

/*
count_flight_segments	count_tickets_by_segment
4						542,759		(A(#) > B(#) > C(#) > D(#) > E)
3						1,144,755
2						2,567,205
1						16,840,546

*/

-- Quick validation count(*) from segments vs. count distinct(flight_id) from segments
select 'count_segments' as count_type
,count(*) as count_x 

from demo_2y.bookings.segments group by 1

UNION ALL

select 'count_flightid' as count_type
,count(*) as count_x
from 
(select flight_id from demo_2y.bookings.segments group by 1) a
group by 1
;

/*
count_type			count_x
count_flightid		133,795
count_segments		27,580,257

*/


/*

** Refer to Airline Data Analytics document for problem statements and related analytical directives to take...

Issue#1: Keeping routes active too long into low demand seasons...


*/

-- Example - Step 2 
-- ticket, flight_id, scheduled_departure to MCO

DROP TABLE IF EXISTS demo_2y.bookings.routes_to_MCO;
CREATE TABLE demo_2y.bookings.routes_to_MCO AS

-- select count(*)
-- from
-- (
select b.book_ref
,b.book_date
,b.total_amount
,b.total_ticket_price
,a.*

from

-- 'MCO' segments w/ ticket and schedule info
-- x-ref scheduled_departure w/ validity tstzrange
-- case when scheduled_departure between lower(validity) and upper(prev_validity) (** Prompt?)

(select a.ticket_no
,a.flight_id
,a.fare_conditions
,a.price as segment_price

,b.departure_airport
,c1.airport_nm_long_desc as departure_airport_nm
,b.arrival_airport
,c2.airport_nm_long_desc as arrival_airport_nm
,b.scheduled_departure
,b.scheduled_arrival
,round(CAST((point(c1.coordinates) <@> point(c2.coordinates)) * 1.609344 AS numeric), 0) as distance_km

from demo_2y.bookings.segments as a

inner join

(select flight_id
,departure_airport
,arrival_airport
,scheduled_departure
,scheduled_arrival

from demo_2y.bookings.timetable
where arrival_airport = 'MCO'
group by 1,2,3,4,5) as b 
on a.flight_id = b.flight_id

left join 

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc
,coordinates

from demo_2y.bookings.airports_data) as c1 on b.departure_airport = c1.airport_code

left join

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc
,coordinates

from demo_2y.bookings.airports_data) as c2 on b.arrival_airport = c2.airport_code

) a 

left join 

-- select count(*)
-- from
-- (select * from
(select a.book_ref
,a.book_date
,a.total_amount
,b.ticket_no
,c.total_ticket_price

from demo_2y.bookings.bookings as a
left join demo_2y.bookings.tickets as b on a.book_ref = b.book_ref
left join 
(select ticket_no
,sum(price) as total_ticket_price
from demo_2y.bookings.segments
group by 1) as c on b.ticket_no = c.ticket_no) b on a.ticket_no = b.ticket_no
-- ) a
;

select count(*) from demo_2y.bookings.routes_to_MCO;

-- Get sample of 20 bookings to check booking total amount against ticket prices.

select b.*

from 

(
select book_ref 
,count(ticket_no) as count_tickets
from demo_2y.bookings.routes_to_MCO
group by 1
having count(ticket_no) >=3
order by random()
LIMIT 20
) a

inner join demo_2y.bookings.routes_to_MCO as b on a.book_ref = b.book_ref
order by book_ref, scheduled_departure
;

-- Check 5 booking sample from 20... total amount from booking not matching ticket prices

select a.book_ref
,a.book_date
,a.total_amount

,b.passenger_id
,b.passenger_name

,c.ticket_no
,c.flight_id
,c.fare_conditions
,c.price

,d.scheduled_departure::timestamp as scheduled_departure
,d.scheduled_arrival::timestamp as scheduled_arrival
,c1.airport_code||' - '||c1.airport_nm_long_desc as departure_airport
,c2.airport_code||' - '||c2.airport_nm_long_desc as arrival_airport

from

(select * from demo_2y.bookings.bookings
where 1=1
and book_ref in 
(
'036Q76'
,'1BZM3A'
,'2SWFT3'
,'4EXOQ9'
,'533BFE'
)) as a

left join demo_2y.bookings.tickets as b on a.book_ref = b.book_ref
left join demo_2y.bookings.segments as c on b.ticket_no = c.ticket_no
left join demo_2y.bookings.timetable as d on c.flight_id = d.flight_id

left join 

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc

from demo_2y.bookings.airports_data) as c1 on d.departure_airport = c1.airport_code

left join

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc

from demo_2y.bookings.airports_data) as c2 on d.arrival_airport = c2.airport_code

order by a.book_ref
,d.scheduled_departure
;

/*
Prompt: Analyze the sql in lines 512-562 and the resulting output in the check_pricing_src tab of uploaded spreadsheet. This is a sample of 5 bookings where at least 1 of flights associated with the tickets are arriving in Orlando. It consists of booking total for the entire trip including all flight segments. With the data provided, can you recommend the best pseudo-sql logic to determine the intended destination of the ticket purchaser when booking the ticket? For example, in booking 036Q76, there are 4 passengers traveling with a total of 3 segments originating and ending in Orlando that have arrived in Fort Worth and Charlotte as part of the itinerary.

SQL in lines 404-486 is attempting to capture bookings with destintation of MCO but is only capturing segments in the itinerary that have an arrival_airport of MCO - Orlando International Airport. See 'routes_to_MCO_smpl20' tab in uploaded spreadsheet. The goal is to isolate those bookings and all associated tickets for an intended travel destination of the purchaser in this case Orlando for example.

Please explain your solution and generate output in the form of a valid postgresql SQL script that correctly flags bookings where the destination is Orlando.

Gemini Response:

Logic to Determine Intended Travel Destination

To isolate bookings where Orlando (MCO) is the true intended destination of the purchaser, we must analyze the entire itinerary per ticket/booking and evaluate travel patterns:

Origin / Destination Matching (Round-Trip / Open-Jaw Analysis):
	Identify the Origin Airport (departure airport of the 1st segment in chronological order).
	Identify the Final Destination/Return Airport (arrival airport of the last segment).
	Identify the Turnaround / Farthest Airport (Max Dwell Time): Calculate the layover duration (dwell_hours = next_segment_departure - current_segment_arrival) at each intermediate destination. The airport with the longest ground stay (dwell time) between inbound and outbound flights is the primary intended destination.
Simple Outbound vs. Return Structure:
	For standard round-trip itineraries (Origin A -> B -> A), the point where direction reverses (B) with a stay > 24 hours is the destination.
	If Origin = MCO, then MCO is the home origin, not the travel destination.
	
** SQL Script: calculates segment order, layover durations, origin/destination points, and flags bookings where Orlando (MCO) is the primary intended destination.
*/

-- PostgreSQL Query to Identify Bookings with Intended Destination of Orlando (MCO)

DROP TABLE IF EXISTS demo_2y.bookings.booking_destination;
CREATE TABLE demo_2y.bookings.booking_destination AS

WITH ticket_segments_ordered AS (
    -- Step 1: Sequence all flight segments chronologically per ticket and passenger
    SELECT
        b.book_ref,
        b.book_date,
        b.total_amount,
        t.ticket_no,
        t.passenger_id,
        s.flight_id,
        tt.departure_airport,
        tt.arrival_airport,
        tt.scheduled_departure,
        tt.scheduled_arrival,
        
        -- Segment sequence per ticket
        ROW_NUMBER() OVER (
            PARTITION BY t.ticket_no 
            ORDER BY tt.scheduled_departure
        ) AS seg_num,
        
        -- Total number of segments on this ticket
        COUNT(*) OVER (
            PARTITION BY t.ticket_no
        ) AS total_segs,
        
        -- Next departure time to compute ground layover/dwell hours at arrival_airport
        LEAD(tt.scheduled_departure) OVER (
            PARTITION BY t.ticket_no 
            ORDER BY tt.scheduled_departure
        ) AS next_departure_time
    FROM demo_2y.bookings.bookings b
    JOIN demo_2y.bookings.tickets t 
        ON b.book_ref = t.book_ref
    JOIN demo_2y.bookings.segments s 
        ON t.ticket_no = s.ticket_no
    JOIN demo_2y.bookings.timetable tt 
        ON s.flight_id = tt.flight_id
),

itinerary_dwell_analysis AS (
    -- Step 2: Calculate layover/dwell duration at each arrival airport
    SELECT
        book_ref,
        ticket_no,
        passenger_id,
        seg_num,
        total_segs,
        departure_airport,
        arrival_airport,
        scheduled_departure,
        scheduled_arrival,
        
        -- Flag origin airport (departure of first segment)
        FIRST_VALUE(departure_airport) OVER (
            PARTITION BY ticket_no 
            ORDER BY seg_num
        ) AS origin_airport,
        
        -- Dwell time in hours before the next leg departs (NULL for the final destination segment)
        CASE 
            WHEN next_departure_time IS NOT NULL THEN
                EXTRACT(EPOCH FROM (next_departure_time - scheduled_arrival)) / 3600.0
            ELSE 0 
        END AS dwell_hours
    FROM ticket_segments_ordered
),

destination_candidates AS (
    -- Step 3: Determine the main destination per ticket (max dwell time at non-origin airport)
    SELECT
        book_ref,
        ticket_no,
        passenger_id,
        origin_airport,
        arrival_airport AS candidate_destination,
        dwell_hours,
        ROW_NUMBER() OVER (
            PARTITION BY ticket_no 
            ORDER BY 
                -- Exclude the home origin from destination scoring
                CASE WHEN arrival_airport = origin_airport THEN 1 ELSE 0 END ASC,
                dwell_hours DESC, 
                seg_num ASC
        ) AS dest_rank
    FROM itinerary_dwell_analysis
),

ticket_destinations AS (
    -- Step 4: Extract the top-ranked destination per ticket
    SELECT
        book_ref,
        ticket_no,
        passenger_id,
        origin_airport,
        candidate_destination AS primary_destination,
        dwell_hours AS max_dwell_hours
    FROM destination_candidates
    WHERE dest_rank = 1
)

-- Step 5: Aggregate to Booking level and Flag Orlando (MCO) Intended Destination
SELECT
    td.book_ref,
    MAX(td.origin_airport) AS primary_origin,
    -- Concatenate/summarize primary destinations across tickets in the booking
    STRING_AGG(DISTINCT td.primary_destination, ', ') AS inferred_destinations,
    MAX(td.max_dwell_hours) AS max_stay_hours,
    
    -- Flag = 1 if MCO is the primary intended destination and NOT the origin
    CASE 
        WHEN BOOL_OR(td.primary_destination = 'MCO' AND td.origin_airport <> 'MCO') THEN 1
        ELSE 0
    END AS intended_destination_mco_flag

FROM ticket_destinations td
GROUP BY td.book_ref;

-- Index for performance optimization
CREATE INDEX idx_booking_destination_mco_flag ON demo_2y.bookings.booking_destination(intended_destination_mco_flag);
-- @4:05 PM Monday, September 28, 2026, 
-- create table 'booking_destination' + create idx 4m41s...

-- Count all rows from 'booking_destination'
select count(*)
from 
(select * from demo_2y.bookings.booking_destination
where 1=1
and intended_destination_mco_flag = 1) a
; -- 208,240 total rows

-- Count total bookings from 'booking_destination'
select count(*)
from
(select book_ref from demo_2y.bookings.booking_destination
where 1=1
and intended_destination_mco_flag = 1
group by 1) a
; -- 208,240 unique bookings
 
-- Get sample and check

DROP TABLE IF EXISTS demo_2y.bookings.bkng_dest_smpl_50;
CREATE TABLE demo_2y.bookings.bkng_dest_smpl_50 AS

select b.* 
from
(select book_ref from demo_2y.bookings.booking_destination
where 1=1
and intended_destination_mco_flag = 1
group by 1
order by random()
limit 50) as a

inner join demo_2y.bookings.booking_destination as b on a.book_ref = b.book_ref
;

select * from demo_2y.bookings.bkng_dest_smpl_50
order by book_ref
;

-- Check all bookings from the 50 booking sample and identify all booking scenarios.
-- This is essential to understanding demand/revenue opportunity for different routes.

select a.book_ref
,a.book_date
,a.total_amount

,b.passenger_id
,b.passenger_name

,c.ticket_no
,c.flight_id
,c.fare_conditions
,c.price

,d.scheduled_departure::timestamp as scheduled_departure
,d.scheduled_arrival::timestamp as scheduled_arrival
,c1.airport_code||' - '||c1.airport_nm_long_desc as departure_airport
,c2.airport_code||' - '||c2.airport_nm_long_desc as arrival_airport

from

(select * from demo_2y.bookings.bookings
where 1=1
and book_ref in 
(
select book_ref
from demo_2y.bookings.bkng_dest_smpl_50
)) as a

left join demo_2y.bookings.tickets as b on a.book_ref = b.book_ref
left join demo_2y.bookings.segments as c on b.ticket_no = c.ticket_no
left join demo_2y.bookings.timetable as d on c.flight_id = d.flight_id

left join 

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc

from demo_2y.bookings.airports_data) as c1 on d.departure_airport = c1.airport_code

left join

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc

from demo_2y.bookings.airports_data) as c2 on d.arrival_airport = c2.airport_code

order by a.book_ref
,d.scheduled_departure
;

-- CoPilot version of booking_destination (MCO) for comparison

DROP TABLE IF EXISTS demo_2y.bookings.booking_destination_cplt;
CREATE TABLE demo_2y.bookings.booking_destination_cplt AS
WITH itinerary AS
(
    SELECT
        b.book_ref,
        t.ticket_no,
        t.passenger_id,
        s.flight_id,
        tt.departure_airport,
        tt.arrival_airport,
        tt.scheduled_departure,
        tt.scheduled_arrival,

        ROW_NUMBER() OVER
        (
            PARTITION BY t.ticket_no
            ORDER BY tt.scheduled_departure
        ) AS seg_seq,

        LEAD(tt.scheduled_departure) OVER
        (
            PARTITION BY t.ticket_no
            ORDER BY tt.scheduled_departure
        ) AS next_departure
    FROM demo_2y.bookings.bookings b
    JOIN demo_2y.bookings.tickets t
        ON b.book_ref = t.book_ref
    JOIN demo_2y.bookings.segments s
        ON t.ticket_no = s.ticket_no
    JOIN demo_2y.bookings.timetable tt
        ON s.flight_id = tt.flight_id
),

airport_stays AS
(
    SELECT
        book_ref,
        ticket_no,
        passenger_id,
        arrival_airport,

        COALESCE(
            EXTRACT(
                EPOCH FROM
                (
                    next_departure
                    - scheduled_arrival
                )
            ) / 3600.0,
            999999
        ) AS dwell_hours
    FROM itinerary
),

destination_scores AS
(
    SELECT
        book_ref,
        arrival_airport,

        SUM(dwell_hours) AS total_dwell_hours,
        COUNT(*)         AS arrival_count
    FROM airport_stays
    GROUP BY
        book_ref,
        arrival_airport
),

ranked_destinations AS
(
    SELECT
        ds.*,

        ROW_NUMBER() OVER
        (
            PARTITION BY book_ref
            ORDER BY
                total_dwell_hours DESC,
                arrival_count DESC
        ) AS rn
    FROM destination_scores ds
)

SELECT
    book_ref,

    arrival_airport AS inferred_destination,

    total_dwell_hours,

    CASE
        WHEN arrival_airport = 'MCO'
        THEN 1
        ELSE 0
    END AS intended_destination_mco_flag

FROM ranked_destinations
WHERE rn = 1;

-- Get MCO bookings

select count(*) from
(SELECT *
FROM demo_2y.bookings.booking_destination_cplt
WHERE intended_destination_mco_flag = 1) a
; -- 147589 total rows

select count(*) from
(SELECT book_ref from demo_2y.bookings.booking_destination_cplt
WHERE intended_destination_mco_flag = 1
group by 1) a
; -- 147589 unique book_ref rows

select b.*

from 

(select book_ref 
from demo_2y.bookings.booking_destination_cplt
where 1=1
and intended_destination_mco_flag = 1
group by 1
order by random()
limit 25) as a

inner join

(select * from demo_2y.bookings.booking_destination_cplt) as b on a.book_ref = b.book_ref
;

-- Check validity of inferred_destination from Copilot SQL

select a.book_ref
,a.book_date
,a.total_amount

,b.passenger_id
,b.passenger_name

,c.ticket_no
,c.flight_id
,c.fare_conditions
,c.price

,d.scheduled_departure::timestamp as scheduled_departure
,d.scheduled_arrival::timestamp as scheduled_arrival
,c1.airport_code||' - '||c1.airport_nm_long_desc as departure_airport
,c2.airport_code||' - '||c2.airport_nm_long_desc as arrival_airport

from

(select * from demo_2y.bookings.bookings
where 1=1
and book_ref in 
(
'6SDFYG'
,'7A8W6M'
,'A2Y42A'
,'CAIP58'
,'JNT1UM'
,'K24PHE'
)) as a

left join demo_2y.bookings.tickets as b on a.book_ref = b.book_ref
left join demo_2y.bookings.segments as c on b.ticket_no = c.ticket_no
left join demo_2y.bookings.timetable as d on c.flight_id = d.flight_id

left join 

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc

from demo_2y.bookings.airports_data) as c1 on d.departure_airport = c1.airport_code

left join

(select airport_code
,airport_name ->> 'en' AS airport_nm_long_desc

from demo_2y.bookings.airports_data) as c2 on d.arrival_airport = c2.airport_code

order by a.book_ref
,d.scheduled_departure
;

/*
@12:53 PM Monday, October 12, 2026		Monday

** Submit prompt to analyze Gemini vs. CoPilot approaches and reason out the best apporach for demand signal inference.

Refer to lines 132-153 in 'demo_airline_v2_sql_summary.txt'


*/

/* 
@5:16 PM Tuesday, September 29, 2026

Generate FAKE TRANSACTIONAL data using faker?

table_name			row_count
airplanes_data		10
airports_data		5,501
boarding_passes		26,299,160 +
bookings			9,706,657 +
flights				135,571
routes				7,242
seats				1,741
segments			27,580,257 +
tickets				21,095,265 +
timetable			135,571

Goal is to generate additional data for this subset of existing tables:

bookings
tickets
segments
boarding_passes

Get all rows from tables we are not generating fake data for:
airplanes_data
airports_data
flights
routes
seats
timetable

Get samples from tables that fake data being created for (enough to id a pattern) for faker to use in generating realistic fake transactional data.
*/

-- Copy output of following select queries to excel workbook: 'pg airline 2y data context_v2.xlsx'
select * from demo_2y.bookings.airplanes_data;
select * from demo_2y.bookings.airports_data;
select * from demo_2y.bookings.flights;
select * from demo_2y.bookings.routes;
select * from demo_2y.bookings.seats;
select * from demo_2y.bookings.timetable;

-- Check bookings for existing book_date range
SELECT
    MIN(DATE_TRUNC('month', book_date)::date) AS earliest_booking_date,
    MAX(DATE_TRUNC('month', book_date)::date) AS most_recent_booking_date
FROM demo_2y.bookings.bookings;

/*
earliest_booking_date	most_recent_booking_date
2025-08-01				2027-08-01

8/1/25 to 8/1/27

*/

-- Generate bookings from 8/2/27 through 10/31/27
-- Using patterns in book_ref volume by book_date in sample, generate synthetic fake data for 9/1/27 to 11/30/27

select b.*

from

(select book_ref 
from demo_2y.bookings.bookings
where 1=1
and date(book_date::timestamptz) between '2026-08-02' and '2026-10-31'
group by 1
order by random()
limit 10000) as a

inner join (select * from demo_2y.bookings.bookings) as b on a.book_ref = b.book_ref
order by book_date
;

-- generate a csv w/ all unique book_refs from source.

select book_ref from demo_2y.bookings.bookings group by 1;

-- Refer to demo_airline_py.py
-- synthetic data created and saved as a csv file: 'synthetic_bookings_q3_2027.csv'

-- Create target bookings table for load.

DROP TABLE IF EXISTS bookings.bookings_q3_2027;
CREATE TABLE bookings.bookings_q3_2027 (
	book_ref bpchar(6),
	book_date TIMESTAMPTZ DEFAULT NOW() NOT NULL,
	total_amount NUMERIC(10,2) NOT NULL
);

-- Switch to Ubuntu shell Prompt
-- path to file generated in python from faker:
-- /mnt/c/Users/Gogie Malathu/Documents/AnalyticsProjects/pg_demo_airline_1y_booking/synthetic_bookings_q3_2027.csv

mg_abraham@WINDOWS-UOQCCU3:~$ sudo -i -u postgres psql

-- psql interactive prompt
postgres=# \c demo_2y
demo_2y=# \copy bookings.bookings_q3_2027 FROM '/mnt/c/Users/Gogie Malathu/Documents/AnalyticsProjects/pg_demo_airline_1y_booking/synthetic_bookings_q3_2027.csv' WITH (FORMAT csv, HEADER true)
COPY 1222087
demo_2y=#
-- COPY 1222087 return value indicates data from csv successully loaded to:
-- demo_2y.bookings.synthetic_bookings_q3_2027

-- Check uniqueness by count(*) and count distinct... synthetic bookings
select count(*) from demo_2y.bookings.bookings_q3_2027; -- 1222087 total bookings/rows
select count(*) from
(select book_ref
from demo_2y.bookings.bookings_q3_2027
group by 1) a
; -- 1222087 unique bookings/rows
select count(*) from demo_2y.bookings.bookings; -- 9706657 total original bookings

-- Check uniqueness of book_ref across original and synthetic data

-- Get count of UNION all between source and synthetic bookings data
select count(*) from
(select *

from

(select book_ref from demo_2y.bookings.bookings
union all
select book_ref from demo_2y.bookings.bookings_q3_2027) a) a
; -- 10,928,744 total rows (bookings between original + faker data)

-- Get count of distinct book_ref between source and synthetic.
select count(*) from
(select book_ref
from
(select book_ref from demo_2y.bookings.bookings
union all
select book_ref from demo_2y.bookings.bookings_q3_2027) a
group by 1) a
; -- 10,928,744 total rows (bookings between original + faker data)

select * from demo_2y.bookings.bookings_q3_2027
where 1=1
order by random()
limit 50;

-- Generate ticket data associated with book_ref in new data generated in bookings.
-- Get tickets sample to use for context in generating synthetic tickets data
select b.*

from

(select book_ref 
from demo_2y.bookings.tickets
where 1=1
group by 1
order by random()
limit 10000) as a

inner join (select * from demo_2y.bookings.tickets) as b on a.book_ref = b.book_ref
order by book_date
;

-- Create target tickets table for load.

DROP TABLE IF EXISTS tickets_q3_2027;
CREATE TABLE bookings.tickets_q3_2027 (
	ticket_no VARCHAR(20) NOT NULL,
	book_ref bpchar(6)
	passenger_id VARCHAR(50) NOT NULL,
	passenger_name VARCHAR(50) NOT NULL,
	outbound boolean NOT NULL
);

/*
Switch to Ubuntu shell Prompt

path to file generated in python from faker:
/mnt/c/Users/Gogie Malathu/Documents/AnalyticsProjects/pg_demo_airline_1y_booking/synthetic_tickets_q3_2027.csv

#bash
mg_abraham@WINDOWS-UOQCCU3:~$ sudo -i -u postgres psql

#psql interactive prompt
postgres=# \c demo_2y
demo_2y=# \copy bookings.tickets_q3_2027 FROM '/mnt/c/Users/Gogie Malathu/Documents/AnalyticsProjects/pg_demo_airline_1y_booking/synthetic_tickets_q3_2027.csv' WITH (FORMAT csv, HEADER true)
COPY 1222087
demo_2y=#
-- COPY 1222087 return value indicates data from csv successully loaded to:
-- demo_2y.bookings.synthetic_tickets_q3_2027

*/

select count(*) from demo_2y.bookings.tickets_q3_2027; -- 1222087 total bookings/rows

-- Get sample from 'tickets_q3_2027' joined to bookings_q3_2027

select a.*
,b.ticket_no
,b.passenger_id
,b.passenger_name
,b.outbound

from

(select * from demo_2y.bookings.bookings_q3_2027
where 1=1
order by random()
limit 200) as a

left join demo_2y.bookings.tickets_q3_2027 as b on a.book_ref = b.book_ref
;

/*
Creds to allow LLM to query database in order to respond to prompt requiring EDA in order to fulfill requests in prompts submitted.

export POSTGRES_HOST="172.24.9.235"
export POSTGRES_PORT="5432"
export POSTGRES_DATABASE="demo_2y"
export POSTGRES_USER="postgres"
export POSTGRES_PASSWORD="Ph03n1x117#"


What each line means:

• export: The command that tells the system to make the variable available to other programs and scripts (like Python) running in that terminal session.
• POSTGRES_HOST="172.24.9.235": Sets the IP address where the database server is running.
• POSTGRES_PORT="5432": Sets the port number (5432 is the standard default for PostgreSQL).
• POSTGRES_DATABASE="demo_2y": Specifies the name of the specific database to connect to.
• POSTGRES_USER="postgres": Provides the username for authentication (here, the default admin user).
• POSTGRES_PASSWORD="Ph03n1x117#": Provides the password for that user.

ie.

import os
import psycopg2  # Common PostgreSQL adapter for Python

# Python reads the environment variables you exported
db_host = os.environ.get("POSTGRES_HOST")
db_user = os.environ.get("POSTGRES_USER")
db_pass = os.environ.get("POSTGRES_PASSWORD")
db_name = os.environ.get("POSTGRES_DATABASE")
db_port = os.environ.get("POSTGRES_PORT")

# Connects to the database using those variables
connection = psycopg2.connect(
    host=db_host, user=db_user, password=db_pass, dbname=db_name, port=db_port
)

*/