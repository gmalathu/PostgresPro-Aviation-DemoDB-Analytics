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