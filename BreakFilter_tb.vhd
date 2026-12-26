library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity tb_BreakFilter_simple is
end entity;

architecture sim of tb_BreakFilter_simple is
    signal clk        : std_logic := '0';
    signal res        : std_logic := '0';
    signal flt_clk    : std_logic := '0';

    signal BreakIn    : std_logic := '0';
    signal flt_thresh : unsigned(7 downto 0) := to_unsigned(2, 8);

    signal brk_en     : std_logic := '0';
    signal brk_clr    : std_logic := '0';
    signal brk_safe_h : std_logic := '0';
    signal brk_safe_l : std_logic := '1';
    signal brk_stat   : std_logic;

    signal pwm_in_h   : std_logic := '1';
    signal pwm_in_l   : std_logic := '0';
    signal pwm_out_h  : std_logic;
    signal pwm_out_l  : std_logic;
begin
    -- 1. Такт 100 МГц
    clk <= not clk after 5 ns;

    -- 2. Простой делитель на 4 (чтобы в окне ISim были видны редкие стробы)
    process(res, clk)
        variable cnt : integer := 0;
    begin
        if res = '0' then
            cnt     := 0;
            flt_clk <= '0';
        elsif rising_edge(clk) then
            if cnt = 3 then
                cnt     := 0;
                flt_clk <= '1';
            else
                cnt     := cnt + 1;
                flt_clk <= '0';
            end if;
        end if;
    end process;

    -- 3. DUT
    uut : entity work.BreakFilter
        generic map (
            FltWidth => 8
        )
        port map (
            clk        => clk,
            res        => res,
            flt_clk    => flt_clk,
            BreakIn    => BreakIn,
            flt_thresh => flt_thresh,
            brk_en     => brk_en,
            brk_clr    => brk_clr,
            brk_safe_h => brk_safe_h,
            brk_safe_l => brk_safe_l,
            brk_stat   => brk_stat,
            pwm_in_h   => pwm_in_h,
            pwm_in_l   => pwm_in_l,
            pwm_out_h  => pwm_out_h,
            pwm_out_l  => pwm_out_l
        );

    -- 4. Линейный сценарий (просто смотрим осциллограммы)
    process
    begin
        -- Сброс
        res        <= '0';
        brk_en     <= '0';
        brk_clr    <= '0';
        BreakIn    <= '0';
        flt_thresh <= to_unsigned(2, 8);
        wait for 40 ns;

        res    <= '1';
        brk_en <= '1';
        wait for 40 ns;

        -- Короткий импульс (помеха): должен отфильтроваться
        BreakIn <= '1';
        wait for 30 ns;
        BreakIn <= '0';
        wait for 200 ns;

        -- Реальная авария: держим до срабатывания и защелкивания
        BreakIn <= '1';
        wait for 400 ns;

        -- Пробуем W1C пока BreakIn еще активен (сбрасываться не должно)
        brk_clr <= '1';
        wait for 20 ns;
        brk_clr <= '0';
        wait for 120 ns;

        -- Снимаем аварию и делаем W1C
        BreakIn <= '0';
        wait for 160 ns;
        brk_clr <= '1';
        wait for 20 ns;
        brk_clr <= '0';
        wait for 160 ns;

        -- Снова авария и проверка мгновенного отключения через brk_en = '0'
        BreakIn <= '1';
        wait for 400 ns;
        brk_en  <= '0';
        wait for 120 ns;

        wait;
    end process;
end architecture;