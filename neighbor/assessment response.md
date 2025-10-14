<p align="left">
  <img src="assets/neighbor_logo.png" alt="Neighbor Logo" width="240"/>
</p>

## Marketplace Funnel Analysis - Assessment Response  
**Author:** Paul Brown  
**Date:** October 10, 2025

If you'd like to look at the SQL companion click ![here]((https://github.com/browningtons/job_search/blob/main/neighbor/neighbor%20SQL%20companion.sql))  

### Objective  
Analyze user flow through the marketplace funnel — **Search → Listing View → Reservation → Payment** — to measure conversion efficiency and identify friction points.

**Key Metrics (2023)** 

- **Unique Users**: 7,164
- **Search → View**:  49%
- **View → Book**:   33%
- **Search → Paid**: 16%
- **Median time Search → Paid:** 19.9 hours  

---

### Recommendations  

#### 1a. Improve search relevance & 1b. simplify the booking page
**Problem:** Some users start a search but don’t move to listings, some click on listings but do not book a reservation. 
**Why it matters:** Even a small lift in this step multiplies through the rest of the funnel.  

**What to test**  
- Highlight listings with higher booking or payment rates.  
- Add helpful filters such as *“Instant Book”* or *“Family Friendly.”*  
- Improve ranking logic to better match user intent (demographics, return customer, etc.)
- Test banner call outs e.g. "100% of hosts are indentity verified"
- Show all fees upfront (no surprises).  
- Make the **“Book Now”** button more visible.  
- Remove unnecessary distractions below the fold.

**Success metrics**

- Primary: Viewers per searcher (Search → View conversion).
- Secondary: Booked per viewer (View → Book)
- Composite: Paid per searcher (Search → Paid).
- Speed: time to first view (median seconds from search to first listing view).

**Goal:** Increase the number of users who move from *Search → View.* & *View → Book.*  

---

#### 2. Re-engage users who searched but didn’t book
**Problem**: Many users perform searches but never return, missing out on listings they might have liked.
**Why it matters**: Re-engagement improves lifetime value by converting “cold” searchers into active users without new acquisition costs.

**What to test**
- Send personalized reminder emails or push notifications showing listings similar to what they viewed.
- Add “Saved searches” or “Recently viewed” modules for easy return.
- Test discount or promo prompts (“10% off if you book within 24 hours”).
- Retarget through ads featuring the top-performing listings from that user’s last search type or DMA.

**Success metrics**

- Primary: Re-visit and booking rates for previously inactive users.
- Secondary: Time between first and second session, return search volume.
- Composite: Search → Paid conversion among re-engaged users.

**Goal**: Bring back high-intent users who started searching but didn’t complete a booking.

What additional data would strengthen confidence?

- More traffic sources, UTM, device, pricing, payment failure codes, sales regions, reservation type

## Exploratory Analysis (highlights)
**Funnel snapshot:** Search→Booked = **20.4%** vs **View→Book = 33%**.  

Note: Rates use different denominators by design (see *Definitions*).

Size and scope of the data: Search → Booked Conversion Rate: 20.4%

**Payment stability:** Monthly **Paid Rate ≥94%** across 2023.

![marketplace_funnel](https://github.com/user-attachments/assets/587052d0-fed1-4150-bd55-7b3859ab5bb0)

Pay Rate remains high, with a month never dipping below 94% in 2023

| Month      | Bookings | Paid Bookings | Paid Rate (%) |
|-------------|-----------|---------------|----------------|
| 2023-03-01 | 828 | 787 | 95.05 |
| 2023-04-01 | 840 | 808 | 96.19 |
| 2023-05-01 | 883 | 835 | 94.56 |
| 2023-06-01 | 861 | 815 | 94.66 |
| 2023-07-01 | 903 | 857 | 94.91 |
| 2023-08-01 | 848 | 801 | 94.46 |
| 2023-09-01 | 832 | 785 | 94.35 |
| 2023-10-01 | 835 | 788 | 94.37 |
| 2023-11-01 | 893 | 859 | 96.19 |
| 2023-12-01 | 942 | 896 | 95.12 |

![paid_rate_over_time](https://github.com/user-attachments/assets/00696111-f334-4163-987a-28036768fa0f)

View rates and booking rates remain constant. Data must be randomized with very little variance

![first_channel](https://github.com/user-attachments/assets/63cb0852-18d9-40fb-9c74-be2728a5d982)

Need to investigate time to convert by various categories

![convert_7d](https://github.com/user-attachments/assets/25d2533e-986a-4b67-a7fa-6c5438e22976)

Median time from Search → Paid: 19.9 hours. What can we most control here?

![median_hours_to_paid](https://github.com/user-attachments/assets/7b23cd7a-3a35-42ad-8a7a-0760ca1abc5c)

Portfolio size does not seem to matter with this dataset

![host_efficiency](https://github.com/user-attachments/assets/a6b6d83a-7171-4509-ac54-1d7b9a109724)


