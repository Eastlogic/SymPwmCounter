library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity BreakFilter is
    generic (
        FltWidth : integer := 8
    );
    port (
        clk        : in  std_logic;
        res        : in  std_logic;
        flt_clk    : in  std_logic; -- Строб разрешения фильтра (1 = каждый такт)

        BreakIn    : in  std_logic;
        flt_thresh : in  unsigned(FltWidth - 1 downto 0);

        brk_en     : in  std_logic;
        brk_clr    : in  std_logic; -- Импульс W1C
        brk_safe_h : in  std_logic;
        brk_safe_l : in  std_logic;
        brk_stat   : out std_logic;

        pwm_in_h   : in  std_logic;
        pwm_in_l   : in  std_logic;
        pwm_out_h  : out std_logic;
        pwm_out_l  : out std_logic
    );
end entity;

architecture RTL of BreakFilter is
    signal s_sync_1   : std_logic := '0';
    signal s_sync_2   : std_logic := '0';
    signal s_flt_cnt  : unsigned(FltWidth - 1 downto 0) := (others => '0');
    signal s_flt_trip : std_logic := '0';
    signal s_latch    : std_logic := '0';
    signal s_trip_en  : std_logic;
begin

    process (res, clk)
    begin
        if res = '0' then
            s_sync_1   <= '0';
            s_sync_2   <= '0';
            s_flt_cnt  <= (others => '0');
            s_flt_trip <= '0';
            s_latch    <= '0';
        elsif rising_edge(clk) then
            -- 1. Синхронизация входа
            s_sync_1 <= BreakIn;
            s_sync_2 <= s_sync_1;

            -- 2. Простой фильтр взвода (на спаде аварии сбрасывается сразу)
            if s_sync_2 = '0' then
                s_flt_cnt  <= (others => '0');
                s_flt_trip <= '0';
            elsif flt_clk = '1' then
                if flt_thresh = 0 or s_flt_cnt >= flt_thresh then
                    s_flt_trip <= '1';
                else
                    s_flt_cnt <= s_flt_cnt + 1;
                end if;
            end if;

            -- 3. Защелка с приоритетом отключения канала и безопасным W1C
            if brk_en = '0' then
                s_latch <= '0';
            elsif brk_clr = '1' and s_flt_trip = '0' then
                s_latch <= '0';
            elsif s_flt_trip = '1' then
                s_latch <= '1';
            end if;
        end if;
    end process;

    s_trip_en <= brk_en and s_latch;

    pwm_out_h <= brk_safe_h when s_trip_en = '1' else pwm_in_h;
    pwm_out_l <= brk_safe_l when s_trip_en = '1' else pwm_in_l;
    brk_stat  <= s_latch;
end architecture;