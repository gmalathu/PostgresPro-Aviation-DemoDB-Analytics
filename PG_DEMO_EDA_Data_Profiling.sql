/*
====================================================================================================
FILE: PG_DEMO_EDA_Data_Profiling.sql
DESCRIPTION: Consolidated PostgreSQL EDA, Data Profiling, Feature Engineering, Destination Inference,
             Booking Classification, and Synthetic Data Ingestion Pipeline for `demo_2y`.
PROGRESSION:
  SECTION 1: Core EDA, Data Profiling, Route Validity Engineering & Synthetic Data Load (demo_airline_v2_sql.sql)
  SECTION 2: Ad-Hoc CTE Testing, Split-Ticket & One-Way Destination Logic Refinement (demo_airline_adhoc_sql_20260102.sql)
  SECTION 3: MCO Booking Classification Features & Network-Wide Destination Inference (demo_airline_v3_classify.sql)
====================================================================================================
*/

-- =================================================================================================
-- SECTION 1: CORE EDA, DATA PROFILING & SYNTHETIC DATA AUGMENTATION
-- Source: demo_airline_v2_sql.sql
-- =================================================================================================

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

-- Note: 'timetable' is a view. Convert to table and migrate to Databricks volume as a csv.

CREATE TABLE demo_2y.bookings.tbl_timetable AS 
SELECT * FROM demo_2y.bookings.timetable;

SELECT tablename FROM pg_tables WHERE schemaname = 'bookings';

/*
tablename
airports_data
seats
airplanes_data
tickets
flights
bookings
routes
segments
boarding_passes
booking_1_plus_tkt
routes_ext
routes_to_mco
booking_destination_cplt
bkng_dest_smpl_50
booking_1tkt
mco_booking_class_feat
mco_booking_wo_newfeat
booking_destination_all
bkng_dest_all_smpl_100
dest_all_booking_class_feat
booking_destination
bkng_dest_smpl_25
inferred_dest_non_mco_smpl_25
bookings_q3_2027
tickets_q3_2027
tbl_timetable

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
export POSTGRES_USER="<your_username>"
export POSTGRES_PASSWORD="<your_password>"


What each line means:

• export: The command that tells the system to make the variable available to other programs and scripts (like Python) running in that terminal session.
• POSTGRES_HOST="172.24.9.235": Sets the IP address where the database server is running.
• POSTGRES_PORT="5432": Sets the port number (5432 is the standard default for PostgreSQL).
• POSTGRES_DATABASE="demo_2y": Specifies the name of the specific database to connect to.
• POSTGRES_USER="<your_username>": Provides the username for authentication (here, the default admin user).
• POSTGRES_PASSWORD="<your_password>": Provides the password for that user.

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


-- =================================================================================================
-- SECTION 2: AD-HOC CTE TESTING & REFINED DESTINATION INFERENCE LOGIC
-- Source: demo_airline_adhoc_sql_20260102.sql
-- =================================================================================================

/*
@10:10 AM Tuesday, November 3, 2026

This SQL script file contains adhoc queries made of CTEs in SQL scripts generated by Gemini in answer to prompts.

*/

-- RE: table: booking_destination create a query that samples 5 bookings.
-- CTE: ticket_segments_ordered

WITH ticket_segments_ordered AS (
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
    FROM 	(select * from demo_2y.bookings.bookings 
			where 1=1
			and book_ref in 
			(
			'86LGGF'
			,'9GLU91'
			,'9VR8LW'
			,'AHL2NK'
			,'AW8CUM'
			,'CAN3E5'
			))b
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
	ORDER BY book_ref, scheduled_departure
)

-- destination_candidates AS (
-- Step 3: Determine the main destination per ticket (max dwell time at non-origin airport)
    SELECT
        book_ref,
        ticket_no,
        passenger_id,
        origin_airport,
        arrival_airport AS candidate_destination,
		scheduled_departure,
		scheduled_arrival,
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
ORDER BY book_ref, scheduled_departure

/*
Prompt submitted @3:00 PM Tuesday, November 3, 2026 To Fix previous logic failing to ID intended destination of MCO

Prompt (Follow-Up):

You are an airline operations expert and a postgresql SQL development pro. Refer to the attached files for context into your assigned task. The SQL is stepping through the CTEs used to develop rankings for assignment of intended booking destination of MCO. The data in 'CTE_dest_candidates' tab is the output of the query in lines 11-106. In the first booking example '86LGGF', it assigns a 'dest_rank' of 1 to MCO and MIA but on visual inspection it is clear that the intended destination is MCO. Consider the other 5 bookings in this dataset and it ranks multiple candidate destinations as 1 when on visual inspection it is clear booking '9GLU91' destination is ATL, '9VR8LW' is 'MCO, 'AHL2NK' is 'ATL', 'AW8CUM' is 'MCO' and 'CAN3E5' is a one-way with 2 segments connecting in MCO and terminating in 'MIA'. Please develop more rigorous logic to the original create table 'booking_destination' query that correctly identifies the intended destination as MCO for all bookings in the 'demo_2y.bookings.bookings ' table. 

Response:

Based on the output in the CTE_dest_candidates tab, the previous logic fails on these specific bookings for two critical reasons:   

Partitioning by ticket_no breaks split-ticket itineraries: In bookings like 86LGGF, the passenger's round-trip journey is split into two separate one-way tickets (e.g., ticket ending in 04 for MIA > MCO, and 96 for MCO > MIA). Because the window functions partitioned strictly by ticket_no, the query evaluated each ticket as a standalone one-way trip, resulting in dwell_hours = 0 for all of them and assigning a dest_rank of 1 to every segment's arrival airport.   

Improper handling of true One-Way trips: For booking CAN3E5, the trip is a true one-way journey (DFW > MCO > MIA). The previous logic simply looked for the maximum dwell_hours, incorrectly selecting MCO due to its 18.75-hour layover, even though MIA is the actual final destination where the journey terminates.   

To fix this, the itinerary must be reconstructed by partitioning over book_ref and passenger_id. We can then use FIRST_VALUE (ordered ascending and descending) to compare the initial origin against the final arrival. If they do not match, it is a one-way trip, and the final arrival airport is forced to rank 1. If they do match, it is a round-trip, and we fall back to the maximum dwell_hours while excluding the home origin.

*/

-- New 'booking_destination' create table query logic

DROP TABLE IF EXISTS demo_2y.bookings.booking_destination;

CREATE TABLE demo_2y.bookings.booking_destination AS
WITH passenger_segments AS (
    -- Step 1: Reconstruct the full journey per passenger across the entire booking
    SELECT
        b.book_ref,
        t.passenger_id,
        tt.departure_airport,
        tt.arrival_airport,
        tt.scheduled_departure,
        tt.scheduled_arrival,
        
        -- Sequence segments chronologically per passenger (fixes split-ticket issues)
        ROW_NUMBER() OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure
        ) AS p_seg_num,
        
        -- Total segments per passenger to identify the final leg
        COUNT(*) OVER (
            PARTITION BY b.book_ref, t.passenger_id
        ) AS p_total_segs,
        
        -- Next departure time to compute layover/dwell time
        LEAD(tt.scheduled_departure) OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure
        ) AS next_departure_time,

        -- Identify the initial origin of the journey
        FIRST_VALUE(tt.departure_airport) OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure
        ) AS trip_origin,

        -- Identify the ultimate final arrival of the journey
        FIRST_VALUE(tt.arrival_airport) OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure DESC
        ) AS trip_final_arrival
        
    FROM demo_2y.bookings.bookings b
    JOIN demo_2y.bookings.tickets t 
        ON b.book_ref = t.book_ref
    JOIN demo_2y.bookings.segments s 
        ON t.ticket_no = s.ticket_no
    JOIN demo_2y.bookings.timetable tt 
        ON s.flight_id = tt.flight_id
),

itinerary_analysis AS (
    -- Step 2: Calculate layover durations
    SELECT
        book_ref,
        passenger_id,
        trip_origin,
        trip_final_arrival,
        arrival_airport AS candidate_destination,
        p_seg_num,
        p_total_segs,
        
        -- Calculate ground layover in hours (0 for the final segment)
        CASE 
            WHEN next_departure_time IS NOT NULL THEN
                EXTRACT(EPOCH FROM (next_departure_time - scheduled_arrival)) / 3600.0
            ELSE 0 
        END AS dwell_hours
    FROM passenger_segments
),

destination_candidates AS (
    -- Step 3: Rank destinations based on trip architecture (One-Way vs. Round-Trip)
    SELECT
        book_ref,
        passenger_id,
        trip_origin,
        trip_final_arrival,
        candidate_destination,
        dwell_hours,
        
        ROW_NUMBER() OVER (
            PARTITION BY book_ref, passenger_id 
            ORDER BY 
                CASE 
                    -- RULE A: If it's a One-Way trip, the final arrival is the destination
                    WHEN trip_origin <> trip_final_arrival AND p_seg_num = p_total_segs THEN 0 
                    WHEN trip_origin <> trip_final_arrival THEN 1
                    
                    -- RULE B: If it's a Round-Trip, exclude the home origin and rank by max dwell time
                    WHEN candidate_destination = trip_origin THEN 2
                    ELSE 0 
                END ASC,
                -- Primary sort for round-trips: longest stay
                dwell_hours DESC, 
                -- Tie-breaker to ensure a deterministic rank
                p_seg_num ASC
        ) AS dest_rank
    FROM itinerary_analysis
),

passenger_destinations AS (
    -- Step 4: Extract the top-ranked destination per passenger
    SELECT
        book_ref,
        passenger_id,
        trip_origin,
        candidate_destination AS primary_destination,
        dwell_hours AS max_dwell_hours
    FROM destination_candidates
    WHERE dest_rank = 1
)

-- Step 5: Aggregate to Booking level and Flag MCO intended travel
SELECT
    pd.book_ref,
    MAX(pd.trip_origin) AS primary_origin,
    STRING_AGG(DISTINCT pd.primary_destination, ', ') AS inferred_destinations,
    MAX(pd.max_dwell_hours) AS max_stay_hours,
    
    -- Flag = 1 only if MCO is the intended destination and NOT the home origin
    CASE 
        WHEN BOOL_OR(pd.primary_destination = 'MCO' AND pd.trip_origin <> 'MCO') THEN 1
        ELSE 0
    END AS intended_destination_mco_flag

FROM passenger_destinations pd
GROUP BY pd.book_ref;

select count(*) from demo_2y.bookings.booking_destination;

select intended_destination_mco_flag
,count(book_ref) as count_bookings

from demo_2y.bookings.booking_destination
group by 1
;

/*
intended_destination_mco_flag	count_bookings
0								9,562,529
1								144,128

*/

-- Step through the revised SQL logic for assigning 'intended_destination_mco_flag'
-- Use a sample of 25 book_refs from 'booking_destination'

DROP TABLE IF EXISTS demo_2y.bookings.bkng_dest_smpl_25;
CREATE TABLE demo_2y.bookings.bkng_dest_smpl_25 AS

select b.* 
from
(select book_ref from demo_2y.bookings.booking_destination
where 1=1
and intended_destination_mco_flag = 1
group by 1
order by random()
limit 25) as a

inner join demo_2y.bookings.booking_destination as b on a.book_ref = b.book_ref
;

select * from demo_2y.bookings.bkng_dest_smpl_25
order by book_ref
;

-- Check all bookings from the 25 booking sample and identify all booking scenarios.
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
from demo_2y.bookings.bkng_dest_smpl_25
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

-- Step Through CTEs in new booking_destination query logic.

-- passenger segments
WITH passenger_segments AS (
    -- Step 1: Reconstruct the full journey per passenger across the entire booking
    SELECT
        b.book_ref,
        t.passenger_id,
        tt.departure_airport,
        tt.arrival_airport,
        tt.scheduled_departure,
        tt.scheduled_arrival,
        
        -- Sequence segments chronologically per passenger (fixes split-ticket issues)
        ROW_NUMBER() OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure
        ) AS p_seg_num,
        
        -- Total segments per passenger to identify the final leg
        COUNT(*) OVER (
            PARTITION BY b.book_ref, t.passenger_id
        ) AS p_total_segs,
        
        -- Next departure time to compute layover/dwell time
        LEAD(tt.scheduled_departure) OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure
        ) AS next_departure_time,

        -- Identify the initial origin of the journey
        FIRST_VALUE(tt.departure_airport) OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure
        ) AS trip_origin,

        -- Identify the ultimate final arrival of the journey
        FIRST_VALUE(tt.arrival_airport) OVER (
            PARTITION BY b.book_ref, t.passenger_id 
            ORDER BY tt.scheduled_departure DESC
        ) AS trip_final_arrival
        
    FROM demo_2y.bookings.bookings b
	INNER JOIN demo_2y.bookings.bkng_dest_smpl_25 as b_smpl on b.book_ref = b_smpl.book_ref
    JOIN demo_2y.bookings.tickets t 
        ON b.book_ref = t.book_ref
    JOIN demo_2y.bookings.segments s 
        ON t.ticket_no = s.ticket_no
    JOIN demo_2y.bookings.timetable tt 
        ON s.flight_id = tt.flight_id
-- ORDER BY book_ref, scheduled_departure
),

itinerary_analysis AS (
    SELECT
        book_ref,
        passenger_id,
        trip_origin,
        trip_final_arrival,
        arrival_airport AS candidate_destination,
		scheduled_departure,
		scheduled_arrival,
        p_seg_num,
        p_total_segs,
        
        -- Calculate ground layover in hours (0 for the final segment)
        CASE 
            WHEN next_departure_time IS NOT NULL THEN
                EXTRACT(EPOCH FROM (next_departure_time - scheduled_arrival)) / 3600.0
            ELSE 0 
        END AS dwell_hours
    FROM passenger_segments
	-- ORDER BY book_ref, scheduled_departure, passenger_id
),

destination_candidates AS (
    -- Step 3: Rank destinations based on trip architecture (One-Way vs. Round-Trip)
    SELECT
        book_ref,
        passenger_id,
        trip_origin,
        trip_final_arrival,
        candidate_destination,
		scheduled_departure,
		scheduled_arrival,
        dwell_hours,
        
        ROW_NUMBER() OVER (
            PARTITION BY book_ref, passenger_id 
            ORDER BY 
                CASE 
                    -- RULE A: If it's a One-Way trip, the final arrival is the destination
                    WHEN trip_origin <> trip_final_arrival AND p_seg_num = p_total_segs THEN 0 
                    WHEN trip_origin <> trip_final_arrival THEN 1
                    
                    -- RULE B: If it's a Round-Trip, exclude the home origin and rank by max dwell time
                    WHEN candidate_destination = trip_origin THEN 2
                    ELSE 0 
                END ASC,
                -- Primary sort for round-trips: longest stay
                dwell_hours DESC, 
                -- Tie-breaker to ensure a deterministic rank
                p_seg_num ASC
        ) AS dest_rank
    FROM itinerary_analysis
-- ORDER BY book_ref, scheduled_departure, passenger_id
),

passenger_destinations AS (
    -- Step 4: Extract the top-ranked destination per passenger
    SELECT
        book_ref,
        passenger_id,
        trip_origin,
        candidate_destination AS primary_destination,
		scheduled_departure,
		scheduled_arrival,
        dwell_hours AS max_dwell_hours
    FROM destination_candidates
    WHERE dest_rank = 1
-- ORDER BY book_ref, scheduled_departure, passenger_id
)

-- Step 5: Aggregate to Booking level and Flag MCO intended travel
SELECT
    pd.book_ref,
    MAX(pd.trip_origin) AS primary_origin,
    STRING_AGG(DISTINCT pd.primary_destination, ', ') AS inferred_destinations,
    MAX(pd.max_dwell_hours) AS max_stay_hours,
    
    -- Flag = 1 only if MCO is the intended destination and NOT the home origin
    CASE 
        WHEN BOOL_OR(pd.primary_destination = 'MCO' AND pd.trip_origin <> 'MCO') THEN 1
        ELSE 0
    END AS intended_destination_mco_flag

FROM passenger_destinations pd
GROUP BY pd.book_ref;

/* 
Next generate a sample of 25 bookings with inferred destinations where 'intended_destination_mco_flag' <> 1

Eyeball these full journeys per passenger across the entire booking and verify the inferred destinations are accurate based on the data

*/

DROP TABLE IF EXISTS demo_2y.bookings.inferred_dest_non_MCO_smpl_25;
CREATE TABLE demo_2y.bookings.inferred_dest_non_MCO_smpl_25 AS

select b.* 
from
(select book_ref from demo_2y.bookings.booking_destination
where 1=1
and intended_destination_mco_flag <> 1
group by 1
order by random()
limit 25) as a

inner join demo_2y.bookings.booking_destination as b on a.book_ref = b.book_ref
;

select * from demo_2y.bookings.inferred_dest_non_MCO_smpl_25
order by book_ref
;

-- Check all bookings from the 25 booking sample w/ non MCO inferred destinations 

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
from demo_2y.bookings.inferred_dest_non_MCO_smpl_25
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

-- Get counts of bookings by inferred_destination 
select inferred_destinations
,count(book_ref) as count_bookings

from demo_2y.bookings.booking_destination
group by 1
;


-- =================================================================================================
-- SECTION 3: BOOKING CLASSIFICATION FEATURES & NETWORK-WIDE DESTINATION INFERENCE
-- Source: demo_airline_v3_classify.sql
-- =================================================================================================

/*
@12:37 PM Thursday, October 29, 2026		Classify Bookings w/ Intended Destination MCO (Orlando)

** Prompt (to Gemini): Act as an airline booking classification expert. Your task is to analyze the data in the 'Gemini_booking_destination' tab in the attached spreadsheet and classify bookings into multiple categories based on the features/columns provided. Each booking (book_ref) will have multiple rows corresponding to each ticket segment (ticket_no + flight_id) and are ordered by 'scheduled_departure' date/time in ascending order.

For context, take the examples in cells I4:U23 which represent a total of 6 bookings. Classification would be based on additional columns/features added: # of Passengers, round trip, 1-way, segment_outbnd(# of segments outbound), segments_inbnd(# of segments inbound). Either 'round' or '1-way' must be populated with a 1. Assume 'round' if airport by min(scheduled_departure) = airport by max(scheduled_arrival) when grouped by book_ref, otherwise set '1-way' to 1. Assumption is that MCO-Orlando is destination airport for all bookings in this table, therefore count # of segments from earliest departure airport to MCO as segment_outbnd and count # of segments from MCO arrival airport returning to airport where arrival_airport for max(scheduled_arrival) = arrival_airport for min(scheduled_departure) when grouped by book_ref. If booking is 1-way then leave segments_inbnd blank

Apply this booking classification logic to the data in cells I26:U179. This table is a set of 50 bookings where the inferred destination is MCO. Populate each of the additional columns as instructed:
# of Passengers
round
1-way
segment_outbnd
segments_inbnd

Generate output in the form of a Microsoft Excel worksheet.

** Prompt2 (to Gemini): Next, your task is to apply this logic directly into the SQL that produces the columns I:U along with assignment of values for columns W:AA. 

Write a CREATE TABLE SQL statement derived from SQL in lines 754-801 of uploaded SQL file but instead of joining on book_ref in 'bkng_dest_smpl_50' in table alias 'a', join instead to 'booking_destination'. Create table as 'MCO_BOOKING_CLASS_FEAT'.

Generate your response in the form of a postgreql syntax SQL query.
*/

DROP TABLE IF EXISTS demo_2y.bookings.MCO_BOOKING_CLASS_FEAT;

CREATE TABLE demo_2y.bookings.MCO_BOOKING_CLASS_FEAT AS
WITH base_flight_segments AS (
    -- Step 1: Base query pulling flight segments joined to booking_destination for MCO
    SELECT 
        a.book_ref,
        a.book_date,
        a.total_amount,
		
        b.passenger_id,
        b.passenger_name,
		
        c.ticket_no,
        c.flight_id,
        c.fare_conditions,
        c.price,
		
        d.scheduled_departure::timestamp AS scheduled_departure,
        d.scheduled_arrival::timestamp AS scheduled_arrival,
        d.departure_airport AS dep_code,
        d.arrival_airport AS arr_code,
        c1.airport_code || ' - ' || c1.airport_nm_long_desc AS departure_airport,
        c2.airport_code || ' - ' || c2.airport_nm_long_desc AS arrival_airport
    FROM (
        SELECT * 
        FROM demo_2y.bookings.bookings
        WHERE book_ref IN (
            SELECT book_ref 
            FROM demo_2y.bookings.booking_destination
            WHERE intended_destination_mco_flag = 1
        )
    ) AS a
    LEFT JOIN demo_2y.bookings.tickets AS b 
        ON a.book_ref = b.book_ref
    LEFT JOIN demo_2y.bookings.segments AS c 
        ON b.ticket_no = c.ticket_no
    LEFT JOIN demo_2y.bookings.timetable AS d 
        ON c.flight_id = d.flight_id
    LEFT JOIN (
        SELECT 
            airport_code,
            airport_name ->> 'en' AS airport_nm_long_desc
        FROM demo_2y.bookings.airports_data
    ) AS c1 ON d.departure_airport = c1.airport_code
    LEFT JOIN (
        SELECT 
            airport_code,
            airport_name ->> 'en' AS airport_nm_long_desc
        FROM demo_2y.bookings.airports_data
    ) AS c2 ON d.arrival_airport = c2.airport_code
),

booking_metrics AS (
    -- Step 2: Compute itinerary origin/destination endpoints and passenger count per booking
    SELECT
        book_ref,
        COUNT(DISTINCT passenger_id) AS total_passengers,
        -- Departure airport of earliest leg
        (ARRAY_AGG(dep_code ORDER BY scheduled_departure ASC))[1] AS origin_airport,
        -- Arrival airport of final leg
        (ARRAY_AGG(arr_code ORDER BY scheduled_arrival DESC))[1] AS final_arrival_airport
    FROM base_flight_segments
    GROUP BY book_ref
),

passenger_segment_counts AS (
    -- Step 3: Compute outbound & inbound flight leg counts per passenger
    SELECT
        book_ref,
        passenger_id,
        -- Total flight legs for a single passenger
        COUNT(*) AS total_legs,
        -- Outbound legs: position of MCO in arrival airport sequence (or 1 if starting at MCO)
        COALESCE(
            MAX(CASE WHEN arr_code = 'MCO' THEN seg_seq END),
            1
        ) AS outbound_legs
    FROM (
        SELECT
            book_ref,
            passenger_id,
            arr_code,
            ROW_NUMBER() OVER (
                PARTITION BY book_ref, passenger_id 
                ORDER BY scheduled_departure
            ) AS seg_seq
        FROM base_flight_segments
    ) sub
    GROUP BY book_ref, passenger_id
),

booking_classification AS (
    -- Step 4: Derive classification flags and counts at the booking level
    SELECT
        m.book_ref,
        m.total_passengers,
        CASE WHEN m.origin_airport = m.final_arrival_airport THEN 1 ELSE NULL END AS round_trip,
        CASE WHEN m.origin_airport <> m.final_arrival_airport THEN 1 ELSE NULL END AS one_way,
        p.outbound_legs AS segment_outbnd,
        CASE 
            WHEN m.origin_airport = m.final_arrival_airport THEN (p.total_legs - p.outbound_legs)
            ELSE NULL 
        END AS segments_inbnd
    FROM booking_metrics m
    JOIN (
        SELECT 
            book_ref, 
            MAX(total_legs) AS total_legs, 
            MAX(outbound_legs) AS outbound_legs
        FROM passenger_segment_counts
        GROUP BY book_ref
    ) p ON m.book_ref = p.book_ref
),

ranked_segments AS (
    -- Step 5: Assign row ordering per booking so values are populated only on the first segment row
    SELECT
        s.*,
        ROW_NUMBER() OVER (
            PARTITION BY s.book_ref 
            ORDER BY s.scheduled_departure, s.ticket_no, s.flight_id
        ) AS booking_row_num
    FROM base_flight_segments s
)

-- Final SELECT: Combine flight segment details with classification features (columns W:AA)
SELECT
    r.book_ref,
    r.book_date,
    r.total_amount,
    r.passenger_id,
    r.passenger_name,
    r.ticket_no,
    r.flight_id,
    r.fare_conditions,
    r.price,
    r.scheduled_departure,
    r.scheduled_arrival,
    r.departure_airport,
    r.arrival_airport,
    
    -- Feature W: # of Passengers (populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.total_passengers ELSE NULL END AS num_passengers,
    
    -- Feature X: round trip flag (1 or NULL, populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.round_trip ELSE NULL END AS round,
    
    -- Feature Y: 1-way trip flag (1 or NULL, populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.one_way ELSE NULL END AS "1-way",
    
    -- Feature Z: segment_outbnd (populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.segment_outbnd ELSE NULL END AS segment_outbnd,
    
    -- Feature AA: segments_inbnd (populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.segments_inbnd ELSE NULL END AS segments_inbnd

FROM ranked_segments r
JOIN booking_classification c 
    ON r.book_ref = c.book_ref
ORDER BY 
    r.book_ref, 
    r.scheduled_departure;

-- Create table query that generates table from lines 754-801 in 'demo_airline_v2_sql.sql'

DROP TABLE IF EXISTS demo_2y.bookings.MCO_BOOKING_WO_NEWFEAT;
CREATE TABLE demo_2y.bookings.MCO_BOOKING_WO_NEWFEAT AS

select a1.book_ref
,a1.book_date
,a1.total_amount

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

(select book_ref from demo_2y.bookings.booking_destination
where 1=1
and intended_destination_mco_flag = 1
group by 1) as a

inner join demo_2y.bookings.bookings as a1 on a.book_ref = a1.book_ref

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

-- Check for duplication

select count(*)
from (select distinct book_ref from demo_2y.bookings.MCO_BOOKING_CLASS_FEAT) a;
-- 208240 total bookings.

SELECT count(*) from demo_2y.bookings.MCO_BOOKING_CLASS_FEAT;
-- 624,612 total rows.

select count(*)
from (select distinct book_ref from demo_2y.bookings.MCO_BOOKING_WO_NEWFEAT) a;
-- 208240 total bookings.

SELECT count(*) from demo_2y.bookings.MCO_BOOKING_WO_NEWFEAT;
-- 624,612 total rows.

-- OK. The dataset had consistent # of rows before and after adding the new booking classification features.

-- Get sample of 100 bookings from MCO_BOOKING_CLASS_FEAT

select b.*

from

(select book_ref 
from demo_2y.bookings.MCO_BOOKING_CLASS_FEAT 
group by 1 
order by random()
limit 100) a

inner join

(select * from demo_2y.bookings.MCO_BOOKING_CLASS_FEAT) as b on a.book_ref = b.book_ref
order by book_ref, scheduled_departure, passenger_name
;

/*
** Prompt3 (to Gemini):
Your next task is to generate SQL derived from the CREATE TABLE demo_2y.bookings.booking_destination statement approximately located around lines 588-706 in 'demo_airline_v2_sql.sql'. The select query here aggregates by booking_ref where inferred destinations include MCO. Instead of checking bookings to infer whether the intended destination is MCO - Orlando, re-write this query with the goal of inferring the intended destination based on the features in the ordered set of ticket segments for each booking. In your response, please reason through the business logic needed to accurately determine the intended booking destination and implement the logic in the SQL generated and written in postgresql optimized syntax. Write the SQL as a create table statement and name the table demo_2y.bookings.booking_destination_all.

Alternatively generate a python script that outputs a dataframe with the same columns returned in the output of CREATE TABLE demo_2y.bookings.booking_destination.

** Response3 (Business Logic)

To accurately infer the intended destination for all bookings across the network, the business logic must differentiate between round-trip and one-way travel patterns.

Business Logic Reasoning:

The Shortcoming of Pure Dwell Time: The original logic calculates dwell_hours purely as the time difference between scheduled_arrival and next_departure. While this correctly identifies the turnaround point for round-trip itineraries, it fails on one-way trips. For a one-way trip (e.g., ATL -> DFW -> MCO), the final arrival segment (MCO) has no subsequent departure, resulting in NULL or 0 dwell hours. Consequently, the original query would incorrectly rank a brief intermediate layover (DFW) higher than the true final destination.

One-Way Terminal Indefinite Stay: To resolve this, the logic must identify the true origin of the ticket (FIRST_VALUE(departure_airport)). If a segment has no next_departure and its arrival_airport does not match the origin_airport, it is the terminal point of a one-way or open-jaw ticket. We assign this terminal arrival an infinitely high artificial dwell time (999999.0 hours) to guarantee it ranks as the primary destination.

Round-Trip Home Penalty: If the terminal segment returns to the origin_airport, it receives 0 dwell time, correctly allowing the maximum layover (the true destination) to win.

Aggregation: The top-ranked destinations per ticket are rolled up to the booking level using STRING_AGG. The artificial 999999.0 stay hours for one-way trips are converted back to NULL to reflect that the final stay is open-ended.
*/

DROP TABLE IF EXISTS demo_2y.bookings.booking_destination_all;

CREATE TABLE demo_2y.bookings.booking_destination_all AS

WITH ticket_segments_ordered AS (
    -- Sequence flight segments chronologically per ticket to track passenger routing
    SELECT
        b.book_ref,
        t.ticket_no,
        tt.departure_airport,
        tt.arrival_airport,
        tt.scheduled_departure,
        tt.scheduled_arrival,
        ROW_NUMBER() OVER (PARTITION BY t.ticket_no ORDER BY tt.scheduled_departure) AS seg_num,
        LEAD(tt.scheduled_departure) OVER (PARTITION BY t.ticket_no ORDER BY tt.scheduled_departure) AS next_departure_time
    FROM demo_2y.bookings.bookings b
    JOIN demo_2y.bookings.tickets t 
        ON b.book_ref = t.book_ref
    JOIN demo_2y.bookings.segments s 
        ON t.ticket_no = s.ticket_no
    JOIN demo_2y.bookings.timetable tt 
        ON s.flight_id = tt.flight_id
),

itinerary_origin AS (
    -- Identify the starting point of the ticket to distinguish round-trip returns vs. one-way terminals
    SELECT
        *,
        FIRST_VALUE(departure_airport) OVER (PARTITION BY ticket_no ORDER BY seg_num) AS origin_airport
    FROM ticket_segments_ordered
),

itinerary_dwell_analysis AS (
    -- Assign dwell hours, applying an artificial override for one-way final destinations
    SELECT
        book_ref,
        ticket_no,
        seg_num,
        origin_airport,
        arrival_airport,
        CASE 
            -- Terminal segment of a one-way/open-jaw ticket (indefinite stay)
            WHEN next_departure_time IS NULL AND arrival_airport <> origin_airport THEN 999999.0
            -- Intermediate segment layover calculation
            WHEN next_departure_time IS NOT NULL THEN EXTRACT(EPOCH FROM (next_departure_time - scheduled_arrival)) / 3600.0
            -- Terminal segment returning to origin (round trip)
            ELSE 0.0 
        END AS dwell_hours
    FROM itinerary_origin
),

destination_candidates AS (
    -- Rank candidate destinations by adjusted dwell time
    SELECT
        book_ref,
        ticket_no,
        origin_airport,
        arrival_airport AS candidate_destination,
        dwell_hours,
        ROW_NUMBER() OVER (
            PARTITION BY ticket_no 
            ORDER BY 
                -- Hard penalty against selecting the home origin as a destination
                CASE WHEN arrival_airport = origin_airport THEN 1 ELSE 0 END ASC,
                dwell_hours DESC, 
                seg_num ASC
        ) AS dest_rank
    FROM itinerary_dwell_analysis
),

ticket_destinations AS (
    -- Isolate the primary destination per ticket
    SELECT
        book_ref,
        origin_airport,
        candidate_destination AS primary_destination,
        dwell_hours AS max_dwell_hours
    FROM destination_candidates
    WHERE dest_rank = 1
)

-- Aggregate results to the booking level, matching the original output columns
SELECT
    td.book_ref,
    MAX(td.origin_airport) AS primary_origin,
    STRING_AGG(DISTINCT td.primary_destination, ', ') AS inferred_destinations,
    -- Revert the artificial one-way override to NULL for max_stay_hours
    MAX(CASE WHEN td.max_dwell_hours >= 999999.0 THEN NULL ELSE td.max_dwell_hours END) AS max_stay_hours
--     CASE 
--         WHEN BOOL_OR(td.primary_destination = 'MCO' AND td.origin_airport <> 'MCO') THEN 1
--         ELSE 0
--     END AS intended_destination_mco_flag
FROM ticket_destinations td
GROUP BY td.book_ref;

-- Index for optimization
CREATE INDEX idx_booking_destination_all_mco ON demo_2y.bookings.booking_destination_all(book_ref);

select count(*) from demo_2y.bookings.booking_destination_all; -- 9,706,657 total rows

-- Get sample of 100 random bookings and inferred destinations to test.

DROP TABLE IF EXISTS demo_2y.bookings.bkng_dest_all_smpl_100;
CREATE TABLE demo_2y.bookings.bkng_dest_all_smpl_100 AS

select b.*

from (select book_ref from demo_2y.bookings.booking_destination_all
where 1=1
group by 1
order by random()
limit 100) as a

inner join demo_2y.bookings.booking_destination_all as b on a.book_ref = b.book_ref
;

select * from demo_2y.bookings.bkng_dest_all_smpl_100
order by book_ref
;

-- Check all bookings from the 100 booking sample and identify all booking scenarios.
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
from demo_2y.bookings.bkng_dest_all_smpl_100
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

-- Paste results from query above into 'Gemini_bkng_dest_all_smpl_100' tab of 'pg airline 2y data context.xlsx'

-- Create table with new features added to check bookings source for intended destination (ALL)

DROP TABLE IF EXISTS demo_2y.bookings.DEST_ALL_BOOKING_CLASS_FEAT;

CREATE TABLE demo_2y.bookings.DEST_ALL_BOOKING_CLASS_FEAT AS
WITH base_flight_segments AS (
    -- Step 1: Base query pulling flight segments joined to booking_destination for MCO
    SELECT 
        a.book_ref,
        a.book_date,
        a.total_amount,
		
        b.passenger_id,
        b.passenger_name,
		
        c.ticket_no,
        c.flight_id,
        c.fare_conditions,
        c.price,
		
        d.scheduled_departure::timestamp AS scheduled_departure,
        d.scheduled_arrival::timestamp AS scheduled_arrival,
        d.departure_airport AS dep_code,
        d.arrival_airport AS arr_code,
        c1.airport_code || ' - ' || c1.airport_nm_long_desc AS departure_airport,
        c2.airport_code || ' - ' || c2.airport_nm_long_desc AS arrival_airport
    FROM (
        SELECT * 
        FROM demo_2y.bookings.bookings
        WHERE book_ref IN (
            SELECT book_ref 
            FROM demo_2y.bookings.booking_destination_all
            -- WHERE intended_destination_mco_flag = 1
        )
    ) AS a
    LEFT JOIN demo_2y.bookings.tickets AS b 
        ON a.book_ref = b.book_ref
    LEFT JOIN demo_2y.bookings.segments AS c 
        ON b.ticket_no = c.ticket_no
    LEFT JOIN demo_2y.bookings.timetable AS d 
        ON c.flight_id = d.flight_id
    LEFT JOIN (
        SELECT 
            airport_code,
            airport_name ->> 'en' AS airport_nm_long_desc
        FROM demo_2y.bookings.airports_data
    ) AS c1 ON d.departure_airport = c1.airport_code
    LEFT JOIN (
        SELECT 
            airport_code,
            airport_name ->> 'en' AS airport_nm_long_desc
        FROM demo_2y.bookings.airports_data
    ) AS c2 ON d.arrival_airport = c2.airport_code
),

booking_metrics AS (
    -- Step 2: Compute itinerary origin/destination endpoints and passenger count per booking
    SELECT
        book_ref,
        COUNT(DISTINCT passenger_id) AS total_passengers,
        -- Departure airport of earliest leg
        (ARRAY_AGG(dep_code ORDER BY scheduled_departure ASC))[1] AS origin_airport,
        -- Arrival airport of final leg
        (ARRAY_AGG(arr_code ORDER BY scheduled_arrival DESC))[1] AS final_arrival_airport
    FROM base_flight_segments
    GROUP BY book_ref
),

passenger_segment_counts AS (
    -- Step 3: Compute outbound & inbound flight leg counts per passenger
    SELECT
        book_ref,
        passenger_id,
        -- Total flight legs for a single passenger
        COUNT(*) AS total_legs,
        -- Outbound legs: position of MCO in arrival airport sequence (or 1 if starting at MCO)
        COALESCE(
            MAX(CASE WHEN arr_code = 'MCO' THEN seg_seq END),
            1
        ) AS outbound_legs
    FROM (
        SELECT
            book_ref,
            passenger_id,
            arr_code,
            ROW_NUMBER() OVER (
                PARTITION BY book_ref, passenger_id 
                ORDER BY scheduled_departure
            ) AS seg_seq
        FROM base_flight_segments
    ) sub
    GROUP BY book_ref, passenger_id
),

booking_classification AS (
    -- Step 4: Derive classification flags and counts at the booking level
    SELECT
        m.book_ref,
        m.total_passengers,
        CASE WHEN m.origin_airport = m.final_arrival_airport THEN 1 ELSE NULL END AS round_trip,
        CASE WHEN m.origin_airport <> m.final_arrival_airport THEN 1 ELSE NULL END AS one_way,
        p.outbound_legs AS segment_outbnd,
        CASE 
            WHEN m.origin_airport = m.final_arrival_airport THEN (p.total_legs - p.outbound_legs)
            ELSE NULL 
        END AS segments_inbnd
    FROM booking_metrics m
    JOIN (
        SELECT 
            book_ref, 
            MAX(total_legs) AS total_legs, 
            MAX(outbound_legs) AS outbound_legs
        FROM passenger_segment_counts
        GROUP BY book_ref
    ) p ON m.book_ref = p.book_ref
),

ranked_segments AS (
    -- Step 5: Assign row ordering per booking so values are populated only on the first segment row
    SELECT
        s.*,
        ROW_NUMBER() OVER (
            PARTITION BY s.book_ref 
            ORDER BY s.scheduled_departure, s.ticket_no, s.flight_id
        ) AS booking_row_num
    FROM base_flight_segments s
)

-- Final SELECT: Combine flight segment details with classification features (columns W:AA)
SELECT
    r.book_ref,
    r.book_date,
    r.total_amount,
    r.passenger_id,
    r.passenger_name,
    r.ticket_no,
    r.flight_id,
    r.fare_conditions,
    r.price,
    r.scheduled_departure,
    r.scheduled_arrival,
    r.departure_airport,
    r.arrival_airport,
    
    -- Feature W: # of Passengers (populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.total_passengers ELSE NULL END AS num_passengers,
    
    -- Feature X: round trip flag (1 or NULL, populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.round_trip ELSE NULL END AS round,
    
    -- Feature Y: 1-way trip flag (1 or NULL, populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.one_way ELSE NULL END AS "1-way",
    
    -- Feature Z: segment_outbnd (populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.segment_outbnd ELSE NULL END AS segment_outbnd,
    
    -- Feature AA: segments_inbnd (populated on 1st segment row only)
    CASE WHEN r.booking_row_num = 1 THEN c.segments_inbnd ELSE NULL END AS segments_inbnd

FROM ranked_segments r
JOIN booking_classification c 
    ON r.book_ref = c.book_ref
ORDER BY 
    r.book_ref, 
    r.scheduled_departure;
